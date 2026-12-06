// ---------------------------------------------------------------------------
// Purchasing — requisitions, approvals and purchase orders
// ---------------------------------------------------------------------------
// The loop is: someone asks, someone else approves, an order goes to a
// supplier. The middle step is the one the module exists for, so the page is
// built around explaining it rather than around the forms.
//
// Every approval control says what the rule is before it is pressed — who has
// to approve this amount, and whether you are disqualified because you raised
// it. The database enforces both regardless; a screen that only reported the
// refusal afterwards would teach people that the system is arbitrary.
// ---------------------------------------------------------------------------

import { useEffect, useMemo, useState } from "react";
import {
  Undo2,
  Truck,
  BookOpenCheck,
  ClipboardList,
  FileText,
  Plus,
  Check,
  X,
  Send,
  ShieldCheck,
  Trash2,
  ShoppingCart,
  Search, FileSignature, PackageCheck, Receipt, Wallet, ChartNoAxesCombined,
} from "lucide-react";
import { Banknote, CheckCircle2 } from "lucide-react";
import { toast } from "sonner";
import { TakingsTab } from "@/components/purchasing/takings-tab";
import { AccountingTab } from "@/components/purchasing/accounting-tab";
import { useCanReadSection, useCanWriteSection } from "@/stores/access-store";

import { PageHeader } from "@/components/layout/page-header";
import { EmptyState } from "@/components/shared/empty-state";
import { PermissionGate } from "@/components/shared/permission-gate";
import { CurrencyDisplay } from "@/components/shared/currency-display";
import { StatusChip, type StatusTone } from "@/components/shared/status-chip";
import { RowAction, RowActions } from "@/components/shared/row-actions";
import {
  DensityToggle,
  useTableDensity,
} from "@/components/shared/table-density";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Textarea } from "@/components/ui/textarea";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import {
  Table,
  TableBody,
  TableCell,
  TableHead,
  TableHeader,
  TableRow,
} from "@/components/ui/table";
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { parStatus } from "@/engine/inventory";
import { toDecimal } from "@/engine/cost-engine";
import { fetchStockLevels, fetchAllProductSuppliers } from "@/data/repository";
import { useProductStore } from "@/stores/product-store";
import {
  canApprove,
  requiredRoleFor,
  draftOrdersFrom,
  type PurchaseStatus,
} from "@/engine/purchasing";
import { nextReferenceLocal, unitCode } from "@/engine/references";
import {
  fetchRequisitions,
  fetchPurchaseOrders,
  fetchBusinessUnits,
  fetchApprovalPolicies,
  fetchSuppliers,
  fetchMyRole,
  createRequisition,
  createPurchaseOrder,
  setRequisitionStatus,
  setPurchaseOrderStatus,
  fetchOrderSendEvidence,
  describeOrderSend,
  recordApproval,
  type Requisition,
  type PurchaseOrder,
  type BusinessUnit,
  type Supplier,
} from "@/data/repository";
import type { ApprovalPolicy, OrgRole } from "@/engine/purchasing";
import { isSupabaseConfigured } from "@/lib/supabase";
import { DEFAULT_TAX_PERCENT } from "@/lib/constants";
import {
  ReceivingTab,
  InvoicesTab,
  BudgetsTab,
  AnalyticsTab,
  ContractsTab,
  SourcingTab,
} from "@/components/purchasing/finance-tabs";
import {
  fetchGoodsReceipts,
  fetchSupplierInvoices,
  fetchBudgetPositions,
  fetchTolerances,
  fetchContracts,
  fetchContractAttention,
  fetchRfqs,
  type GoodsReceiptRow,
  type SupplierInvoice,
  type Contract,
  type Rfq,
} from "@/data/repository";
import type { BudgetPosition, Tolerances } from "@/engine/invoice-matching";
import { ReturnsPanel } from "@/components/purchasing/returns-panel";
import { LandedCostPanel } from "@/components/purchasing/landed-cost-panel";

/*
 * Nine statuses, five tones. ORDERED and PARTIALLY_RECEIVED share one because
 * the difference between them is a quantity, which the Lines column already
 * carries; inventing a sixth colour for it would be colour doing a number's
 * job. The three dormant ones — DRAFT, CANCELLED, CLOSED — are neutral
 * because none of them is anybody's outstanding work.
 */
const STATUS_TONE: Record<string, StatusTone> = {
  DRAFT: "neutral",
  SUBMITTED: "warning",
  APPROVED: "success",
  REJECTED: "danger",
  CANCELLED: "neutral",
  ORDERED: "info",
  PARTIALLY_RECEIVED: "info",
  RECEIVED: "success",
  CLOSED: "neutral",
};

function StatusBadge({ status }: { status: PurchaseStatus }) {
  return (
    <StatusChip tone={STATUS_TONE[status]}>
      {status.toLowerCase().replace("_", " ")}
    </StatusChip>
  );
}

export function PurchasingPage() {
  const products = useProductStore((s) => s.products);
  const [requisitions, setRequisitions] = useState<Requisition[]>([]);
  const [orders, setOrders] = useState<PurchaseOrder[]>([]);
  const [businessUnits, setBusinessUnits] = useState<BusinessUnit[]>([]);
  const canSeeRevenue = useCanReadSection("REVENUE");
  const canSetRevenue = useCanWriteSection("REVENUE");
  const canWritePurchasing = useCanWriteSection("PURCHASING");
  const [policies, setPolicies] = useState<ApprovalPolicy[]>([]);
  const [suppliers, setSuppliers] = useState<Supplier[]>([]);
  const [receipts, setReceipts] = useState<GoodsReceiptRow[]>([]);
  const [invoices, setInvoices] = useState<SupplierInvoice[]>([]);
  const [budgets, setBudgets] = useState<BudgetPosition[]>([]);
  const [tolerances, setTolerances] = useState<Tolerances | null>(null);
  const [contracts, setContracts] = useState<Contract[]>([]);
  const [rfqs, setRfqs] = useState<Rfq[]>([]);
  const [contractAttention, setContractAttention] = useState<
    Awaited<ReturnType<typeof fetchContractAttention>>
  >([]);
  // Stock levels, so a requisition can be built from what is actually short
  // rather than from memory.
  const [levels, setLevels] = useState<
    Map<string, { onHand: number; lastMovementAt: string | null }>
  >(new Map());
  /*
   * Every supplier a product can be bought from, not just its preferred one.
   *
   * Filtering on products.supplier_id would show only where each thing
   * normally comes from, which is exactly the wrong answer for the question
   * this filter exists to answer — "what can I get from this supplier" is
   * asked precisely when the usual one cannot deliver.
   */
  const [supplierLinks, setSupplierLinks] = useState<Map<string, Set<string>>>(new Map());
  const [me, setMe] = useState<{ email: string | null; role: OrgRole } | null>(null);
  const [loading, setLoading] = useState(true);
  const [creating, setCreating] = useState(false);
  const [deciding, setDeciding] = useState<Requisition | null>(null);
  const [ordering, setOrdering] = useState<Requisition | null>(null);
  // One call for the page: requisitions and orders are the same list of
  // documents under two names, and they should not disagree about row height.
  const [density, setDensity] = useTableDensity();

  async function load() {
    if (!isSupabaseConfigured) {
      setLoading(false);
      return;
    }
    setLoading(true);
    try {
      const [r, o, c, p, s, role, gr, inv, bud, tol] = await Promise.all([
        fetchRequisitions(),
        fetchPurchaseOrders(),
        fetchBusinessUnits(),
        fetchApprovalPolicies(),
        fetchSuppliers(),
        fetchMyRole(),
        fetchGoodsReceipts(),
        fetchSupplierInvoices(),
        fetchBudgetPositions(),
        fetchTolerances(),
      ]);
      const [ctr, ctrAtt, lv, links] = await Promise.all([
        fetchContracts(), fetchContractAttention(), fetchStockLevels(),
        fetchAllProductSuppliers(),
      ]);
      const bySupplier = new Map<string, Set<string>>();
      for (const l of links) {
        const set = bySupplier.get(l.supplierId) ?? new Set<string>();
        set.add(l.productId);
        bySupplier.set(l.supplierId, set);
      }
      setSupplierLinks(bySupplier);
      setContracts(ctr); setContractAttention(ctrAtt); setLevels(lv);
      setRfqs(await fetchRfqs());
      setRequisitions(r);
      setOrders(o);
      setBusinessUnits(c);
      setPolicies(p);
      setSuppliers(s);
      setReceipts(gr);
      setInvoices(inv);
      setBudgets(bud);
      setTolerances(tol);
      const { data } = await (
        await import("@/lib/supabase")
      ).supabase!.auth.getUser();
      setMe({ email: data.user?.email ?? null, role: role ?? "VIEWER" });
    } catch (err) {
      toast.error("Could not load purchasing", {
        description: err instanceof Error ? err.message : String(err),
      });
    } finally {
      setLoading(false);
    }
  }

  useEffect(() => {
    void load();
     
  }, []);

  const awaiting = requisitions.filter((r) => r.status === "SUBMITTED");

  return (
    <div>
      <PageHeader
        title="Purchasing"
        description="What has been asked for, who approved it, and what was ordered. The person who raises a request cannot approve it."
      >
        <PermissionGate>
          <Button onClick={() => setCreating(true)}>
            <Plus />
            New requisition
          </Button>
        </PermissionGate>
      </PageHeader>

      {me && (
        <p className="mb-4 flex items-center gap-2 text-sm text-muted-foreground">
          <ShieldCheck className="size-4" />
          Signed in as {me.email} with the {me.role} role.
          {awaiting.length > 0 && ` ${awaiting.length} awaiting approval.`}
        </p>
      )}

      {/*
        * Grouped the way buying actually runs, rather than by the order the
        * tabs were built.
        *
        * Sourcing and contracts come first because they settle what a thing
        * costs before anybody asks for it. The chain is the middle, and it is
        * one document under four names — a requisition becomes an order,
        * becomes a delivery, becomes an invoice, carrying the same number
        * throughout. Budgets and analytics watch it.
        *
        * Same shape as the People rail, deliberately: a manager should not
        * have to learn two layouts to ask the same kind of question twice.
        */}
      <Tabs defaultValue="requisitions" orientation="vertical" className="items-start">
        <TabsList variant="line" className="w-52 shrink-0 items-stretch gap-0.5">
          <div aria-hidden="true" className="px-2 pt-1 pb-1.5 text-xs font-medium text-muted-foreground">
            Before you buy
          </div>
          <TabsTrigger value="sourcing" className="justify-start">
            <Search className="size-4" />Sourcing ({rfqs.length})
          </TabsTrigger>
          <TabsTrigger value="contracts" className="justify-start">
            <FileSignature className="size-4" />Contracts ({contracts.length})
          </TabsTrigger>

          <div aria-hidden="true" className="px-2 pt-3 pb-1.5 text-xs font-medium text-muted-foreground">
            The chain
          </div>
          <TabsTrigger value="requisitions" className="justify-start">
            <ClipboardList className="size-4" />Requisitions ({requisitions.length})
          </TabsTrigger>
          <TabsTrigger value="orders" className="justify-start">
            <FileText className="size-4" />Purchase orders ({orders.length})
          </TabsTrigger>
          <TabsTrigger value="receiving" className="justify-start">
            <PackageCheck className="size-4" />Receiving ({receipts.length})
          </TabsTrigger>
          <TabsTrigger value="invoices" className="justify-start">
            <Receipt className="size-4" />Invoices ({invoices.length})
          </TabsTrigger>
          {/* Beside the invoices, because a return and the credit it is owed
              are the same conversation as the order and the delivery, and
              share their number. */}
          <TabsTrigger value="returns" className="justify-start">
            <Undo2 className="size-4" />Returns
          </TabsTrigger>
          {/* Beside receiving, because a freight invoice is about a delivery
              — and arrives days after it, which is why this is not a field
              on the receiving dialog. */}
          <TabsTrigger value="landed" className="justify-start">
            <Truck className="size-4" />Landed cost
          </TabsTrigger>
          {/* After the invoices it exports: approved for payment is where
              this system stops and the accounting package takes over. */}
          <TabsTrigger value="accounting" className="justify-start">
            <BookOpenCheck className="size-4" />Accounting
          </TabsTrigger>

          <div aria-hidden="true" className="px-2 pt-3 pb-1.5 text-xs font-medium text-muted-foreground">
            Watching it
          </div>
          <TabsTrigger value="budgets" className="justify-start">
            <Wallet className="size-4" />Budgets
          </TabsTrigger>
          {/*
            * Beside budgets rather than on a screen of its own. A department's
            * budget, its spend and its takings are read together or they are
            * not read at all, and this page is already where the first two
            * live.
            */}
          {canSeeRevenue && (
            <TabsTrigger value="takings" className="justify-start">
              <Banknote className="size-4" />Takings
            </TabsTrigger>
          )}
          <TabsTrigger value="analytics" className="justify-start">
            <ChartNoAxesCombined className="size-4" />Analytics
          </TabsTrigger>
        </TabsList>

        <TabsContent value="requisitions" className="mt-4">
          {loading ? (
            <p className="py-12 text-center text-sm text-muted-foreground">Loading…</p>
          ) : requisitions.length === 0 ? (
            <EmptyState icon={ClipboardList} title="Nothing requested yet">
              A requisition is how a kitchen asks for something. It is approved by
              somebody other than whoever raised it, then becomes a purchase order
              carrying the same number.
            </EmptyState>
          ) : (
            <div className="rounded-lg border">
              <div className="flex justify-end border-b p-2">
                <DensityToggle value={density} onChange={setDensity} />
              </div>
              {/* Nothing pages this list and an approver works down it, so the
                  Amount and Needs columns have to stay named while they do. */}
              <Table stickyHeader density={density}>
                <TableHeader>
                  <TableRow>
                    <TableHead>Reference</TableHead>
                    <TableHead>Raised by</TableHead>
                    <TableHead>Needed by</TableHead>
                    <TableHead>Lines</TableHead>
                    <TableHead className="text-right">Amount</TableHead>
                    <TableHead>Needs</TableHead>
                    <TableHead>Status</TableHead>
                    <TableHead className="w-px" />
                  </TableRow>
                </TableHeader>
                <TableBody>
                  {requisitions.map((r) => {
                    const needs = requiredRoleFor(r.totalAmount, "REQUISITION", policies);
                    const verdict = me
                      ? canApprove(
                          {
                            status: r.status,
                            totalAmount: r.totalAmount,
                            requestedById: r.requestedById,
                            requestedByEmail: r.requestedByEmail,
                          },
                          { id: null, email: me.email, role: me.role },
                          "REQUISITION",
                          policies,
                        )
                      : null;
                    return (
                      <TableRow key={r.id}>
                        <TableCell className="font-mono text-xs">{r.reference}</TableCell>
                        <TableCell className="text-muted-foreground">
                          {r.requestedByEmail ?? "—"}
                        </TableCell>
                        <TableCell className="text-muted-foreground">
                          {r.neededBy ?? "—"}
                        </TableCell>
                        <TableCell className="text-muted-foreground">
                          {r.lines.length}
                        </TableCell>
                        <TableCell className="text-right tabular-nums">
                          <CurrencyDisplay value={r.totalAmount} />
                        </TableCell>
                        <TableCell className="text-xs text-muted-foreground">
                          {needs ?? "—"}
                        </TableCell>
                        <TableCell>
                          <StatusBadge status={r.status} />
                        </TableCell>
                        <TableCell>
                          <RowActions>
                            <PermissionGate>
                              {r.status === "DRAFT" && (
                                <RowAction
                                  icon={Send}
                                  label="Submit"
                                  context={r.reference}
                                  onClick={async () => {
                                    await setRequisitionStatus(r.id, "SUBMITTED");
                                    await recordApproval("REQUISITION", r.id, "SUBMITTED", null);
                                    toast.success(`${r.reference} submitted`);
                                    await load();
                                  }}
                                />
                              )}
                              {r.status === "SUBMITTED" && (
                                <RowAction
                                  icon={Check}
                                  label="Decide"
                                  context={`on ${r.reference}`}
                                  disabled={!verdict?.allowed}
                                  title={verdict?.reason ?? undefined}
                                  onClick={() => setDeciding(r)}
                                />
                              )}
                              {r.status === "APPROVED" && (
                                <RowAction
                                  icon={FileText}
                                  label="Raise orders"
                                  context={`for ${r.reference}`}
                                  onClick={() => setOrdering(r)}
                                />
                              )}
                            </PermissionGate>
                          </RowActions>
                          {r.status === "SUBMITTED" && verdict && !verdict.allowed && (
                            <p className="mt-1 max-w-xs whitespace-normal text-right text-xs text-muted-foreground">
                              {verdict.reason}
                            </p>
                          )}
                        </TableCell>
                      </TableRow>
                    );
                  })}
                </TableBody>
              </Table>
            </div>
          )}
        </TabsContent>

        <TabsContent value="orders" className="mt-4">
          {orders.length === 0 ? (
            <EmptyState icon={ShoppingCart} title="No purchase orders yet">
              An order is raised from an approved requisition and keeps its number.
              One request goes to one supplier, so it becomes exactly one order, one
              delivery and one invoice.
            </EmptyState>
          ) : (
            <div className="rounded-lg border">
              <div className="flex justify-end border-b p-2">
                <DensityToggle value={density} onChange={setDensity} />
              </div>
              <Table stickyHeader density={density}>
                <TableHeader>
                  <TableRow>
                    <TableHead>Reference</TableHead>
                    <TableHead>Supplier</TableHead>
                    <TableHead>Expected</TableHead>
                    <TableHead className="text-right">Net</TableHead>
                    <TableHead className="text-right">VAT</TableHead>
                    <TableHead className="text-right">Total</TableHead>
                    <TableHead>Status</TableHead>
                    <TableHead className="w-px" />
                  </TableRow>
                </TableHeader>
                <TableBody>
                  {orders.map((o) => (
                    <TableRow key={o.id}>
                      <TableCell className="font-mono text-xs">{o.reference}</TableCell>
                      <TableCell className="font-medium">
                        {o.supplierName ?? "—"}
                      </TableCell>
                      <TableCell className="text-muted-foreground">
                        {o.expectedOn ?? "—"}
                      </TableCell>
                      <TableCell className="text-right tabular-nums">
                        <CurrencyDisplay value={o.subtotal} />
                      </TableCell>
                      <TableCell className="text-right tabular-nums text-muted-foreground">
                        <CurrencyDisplay value={o.taxAmount} />
                      </TableCell>
                      <TableCell className="text-right font-medium tabular-nums">
                        <CurrencyDisplay value={o.totalAmount} />
                      </TableCell>
                      <TableCell>
                        <StatusBadge status={o.status} />
                      </TableCell>
                      <TableCell>
                        <RowActions>
                          <PermissionGate>
                            {o.status === "DRAFT" && (
                              <RowAction
                                icon={CheckCircle2}
                                label="Approve order"
                                context={o.reference}
                                onClick={async () => {
                                  try {
                                    await recordApproval("PURCHASE_ORDER", o.id, "APPROVED", null);
                                    toast.success(`${o.reference} approved`, {
                                      description: "It can now be sent to the supplier.",
                                    });
                                  } catch (err) {
                                    toast.error("Not approved", {
                                      description: err instanceof Error ? err.message : String(err),
                                    });
                                  }
                                }}
                              />
                            )}
                            {o.status === "DRAFT" && (
                              <RowAction
                                icon={Send}
                                label="Send to supplier"
                                context={o.reference}
                                onClick={async () => {
                                  try {
                                    await setPurchaseOrderStatus(o.id, "ORDERED");
                                    const evidence = await fetchOrderSendEvidence(o.id).catch(() => []);
                                    toast.success(`${o.reference} ordered`, {
                                      description: describeOrderSend(evidence),
                                    });
                                    await load();
                                  } catch (err) {
                                    toast.error("Not sent", {
                                      description: err instanceof Error ? err.message : String(err),
                                    });
                                  }
                                }}
                              />
                            )}
                          </PermissionGate>
                        </RowActions>
                      </TableCell>
                    </TableRow>
                  ))}
                </TableBody>
              </Table>
            </div>
          )}
        </TabsContent>

        <TabsContent value="receiving" className="mt-4">
          <ReceivingTab orders={orders} receipts={receipts} onDone={load} />
        </TabsContent>

        <TabsContent value="invoices" className="mt-4">
          <InvoicesTab
            invoices={invoices}
            orders={orders}
            suppliers={suppliers}
            tolerances={tolerances}
            onDone={load}
          />
        </TabsContent>

        <TabsContent value="returns" className="mt-0">

          <ReturnsPanel />

        </TabsContent>

        <TabsContent value="landed" className="mt-4">
          <LandedCostPanel />
        </TabsContent>

        <TabsContent value="accounting" className="mt-4">
          <AccountingTab
            categories={[...new Set(products.map((p) => p.category).filter(Boolean))].sort()}
            canWrite={canWritePurchasing}
          />
        </TabsContent>

        <TabsContent value="budgets" className="mt-4">
          <BudgetsTab positions={budgets} />
        </TabsContent>

        {canSeeRevenue && (
          <TabsContent value="takings" className="mt-4">
            <TakingsTab units={businessUnits} canWrite={canSetRevenue} />
          </TabsContent>
        )}

        <TabsContent value="sourcing" className="mt-4">
          <SourcingTab rfqs={rfqs} suppliers={suppliers} products={products} onDone={load} />
        </TabsContent>

        <TabsContent value="contracts" className="mt-4">
          <ContractsTab contracts={contracts} attention={contractAttention}
            suppliers={suppliers} products={products} onDone={load} />
        </TabsContent>

        <TabsContent value="analytics" className="mt-4">
          <AnalyticsTab orders={orders} invoices={invoices} />
        </TabsContent>
      </Tabs>

      {creating && (
        <NewRequisitionDialog
          products={products}
          suppliers={suppliers}
          levels={levels}
          supplierLinks={supplierLinks}
          businessUnits={businessUnits}
          existingReferences={requisitions.map((r) => r.reference)}
          onClose={() => setCreating(false)}
          onCreated={async () => {
            setCreating(false);
            await load();
          }}
        />
      )}

      {deciding && me && (
        <DecideDialog
          requisition={deciding}
          policies={policies}
          me={me}
          onClose={() => setDeciding(null)}
          onDone={async () => {
            setDeciding(null);
            await load();
          }}
        />
      )}

      {ordering && (
        <RaiseOrdersDialog
          requisition={ordering}
          suppliers={suppliers}
          existingReferences={orders.map((o) => o.reference)}
          onClose={() => setOrdering(null)}
          onDone={async () => {
            setOrdering(null);
            await load();
          }}
        />
      )}
    </div>
  );
}

function NewRequisitionDialog({
  products,
  suppliers,
  businessUnits,
  existingReferences,
  levels,
  supplierLinks,
  onClose,
  onCreated,
}: {
  products: ReturnType<typeof useProductStore.getState>["products"];
  suppliers: Supplier[];
  businessUnits: BusinessUnit[];
  existingReferences: string[];
  levels: Map<string, { onHand: number; lastMovementAt: string | null }>;
  /** Supplier id to the products they sell. */
  supplierLinks: Map<string, Set<string>>;
  onClose: () => void;
  onCreated: () => void | Promise<void>;
}) {
  // New spend is not charged to a closed unit, though the lookup below still
  // has to resolve one for an order that already names it.
  const liveUnits = businessUnits.filter((u) => u.active);
  const [businessUnitId, setBusinessUnitId] = useState(liveUnits[0]?.id ?? "");
  const [neededBy, setNeededBy] = useState("");
  const [justification, setJustification] = useState("");
  const [rows, setRows] = useState<
    { productId: string; quantity: string; unit: string; price: string }[]
  >([{ productId: "", quantity: "", unit: "KG", price: "" }]);
  const [busy, setBusy] = useState(false);

  /*
   * Order by supplier, or by category.
   *
   * A flat list of eleven hundred ingredients is the wrong shape for how
   * ordering actually happens. Nobody sits down to order "things"; they order
   * *from Gading Seafood*, because that supplier delivers on Tuesday and the
   * order has to be in by four — or they order *the seafood*, because the
   * section is short and they will decide who to buy it from after. Both are
   * real, and neither is served by scrolling one alphabetical list.
   *
   * The filter narrows the ingredient dropdowns rather than replacing them, so
   * anything can still be added by name when the buyer knows exactly what they
   * want.
   */
  const [bySupplier, setBySupplier] = useState("");
  const [byCategory, setByCategory] = useState("");

  const categories = useMemo(
    () =>
      [...new Set(products.filter((p) => p.status === "ACTIVE").map((p) => p.category))]
        .filter(Boolean)
        .sort((a, b) => a.localeCompare(b)),
    [products],
  );

  const choosable = useMemo(
    () =>
      products
        .filter((p) => p.status === "ACTIVE")
        // A product counts as this supplier's if they are linked to it at
        // all, with the old single column as a fallback for anything not yet
        // linked.
        .filter((p) =>
          !bySupplier ||
          (supplierLinks.get(bySupplier)?.has(p.id) ?? false) ||
          p.supplierId === bySupplier)
        .filter((p) => !byCategory || p.category === byCategory)
        .sort((a, b) => a.name.localeCompare(b.name)),
    [products, bySupplier, byCategory, supplierLinks],
  );

  /*
   * What the filter says is short.
   *
   * The point of narrowing to a supplier is usually "what do I need from them
   * this week", and answering it by hand means cross-referencing the stock page
   * one line at a time. Shown as a count with one button rather than a second
   * table: the buyer still edits every line afterwards.
   */
  const short = useMemo(
    () =>
      choosable
        .filter((p) => p.parLevel != null)
        .map((p) => {
          const onHand = levels.get(p.id)?.onHand ?? 0;
          const status = parStatus(onHand, p.parLevel, p.reorderPoint);
          return { product: p, onHand, status };
        })
        .filter((x) => x.status === "out" || x.status === "reorder"),
    [choosable, levels],
  );

  function addShortfalls() {
    const already = new Set(rows.map((r) => r.productId).filter(Boolean));
    const added = short
      .filter((x) => !already.has(x.product.id))
      .map((x) => ({
        productId: x.product.id,
        quantity: String(
          toDecimal(x.product.parLevel ?? 0).minus(x.onHand).toDecimalPlaces(4).toNumber(),
        ),
        unit: x.product.packing.totalUnit,
        price: String(x.product.cost.grossPricePerUnit),
      }));
    if (added.length === 0) {
      toast.info("Everything here is already on the requisition");
      return;
    }
    // Drop the blank starter row rather than leaving it above the additions.
    setRows((rs) => [...rs.filter((r) => r.productId), ...added]);
  }

  /*
   * A preview, not an allocation.
   *
   * It shows what the reference will most likely be so the person raising it
   * can quote the number before saving. The one actually stored is allocated
   * by the database at save time, and may differ if somebody else saves first
   * — which is exactly the case that used to produce a duplicate.
   */
  const unit = useMemo(
    () => unitCode(businessUnits.find((c) => c.id === businessUnitId)?.code),
    [businessUnits, businessUnitId],
  );
  const reference = useMemo(
    () => nextReferenceLocal("REQ", unit, existingReferences),
    [existingReferences, unit],
  );

  /*
   * A unit as well as a line, which is new.
   *
   * `requisitions.business_unit_id` is nullable and will stay nullable —
   * there are historic rows with none. But a request raised today with no
   * unit is spend charged to nobody: it drops out of `budget_positions`, and
   * it takes a GEN reference, which is the segment that means "this number
   * cannot tell you whose order it was". The whole argument of migration 0058
   * is that those questions should be answerable, and the cheapest place to
   * keep them answerable is the screen that raises the document.
   */
  const valid = businessUnitId !== "" && rows.some(
    (r) => r.productId && Number(r.quantity) > 0,
  );

  const total = rows.reduce(
    (n, r) => n + (Number(r.quantity) || 0) * (Number(r.price) || 0),
    0,
  );

  function setRow(i: number, patch: Partial<(typeof rows)[number]>) {
    setRows((rs) => rs.map((r, j) => (j === i ? { ...r, ...patch } : r)));
  }

  async function submit() {
    setBusy(true);
    try {
      const chosen = rows
        .filter((r) => r.productId && Number(r.quantity) > 0)
        .map((r) => {
          const product = products.find((p) => p.id === r.productId);
          return {
            productId: r.productId,
            description: product?.name ?? null,
            quantity: Number(r.quantity),
            unit: r.unit,
            estimatedUnitPrice: r.price || product?.cost.grossPricePerUnit || "0",
            suggestedSupplierId: product?.supplierId ?? null,
          };
        });

      /*
       * One request per supplier.
       *
       * A request that covered three suppliers used to become three orders,
       * and then the three orders needed numbers that the one request could
       * not give them. Splitting here instead means every request has exactly
       * one order, one delivery and one invoice, all carrying its number
       * through to payment.
       *
       * Lines with no supplier yet go together into their own request — that
       * is a real pile that needs a decision, not an error to refuse.
       */
      const bySupplier = new Map<string | null, typeof chosen>();
      for (const line of chosen) {
        const key = line.suggestedSupplierId;
        bySupplier.set(key, [...(bySupplier.get(key) ?? []), line]);
      }

      for (const [, group] of bySupplier) {
        await createRequisition({
          // No reference: the database allocates it, so two people saving at
          // once get 001 and 002 rather than colliding.
          unitCode: unit,
          businessUnitId: businessUnitId || null,
          neededBy: neededBy || null,
          justification: justification.trim() || null,
          lines: group.map((l, i) => ({ ...l, lineNumber: i + 1 })),
        });
      }

      const n = bySupplier.size;
      toast.success(
        n === 1
          ? "Requisition created as a draft"
          : `${n} requisitions created, one per supplier`,
        n > 1
          ? { description: "Each becomes one order, so its number follows through to the invoice." }
          : undefined,
      );
      await onCreated();
    } catch (err) {
      toast.error("Could not create the requisition", {
        description: err instanceof Error ? err.message : String(err),
      });
    } finally {
      setBusy(false);
    }
  }

  return (
    <Dialog open onOpenChange={(o) => !o && onClose()}>
      {/* The dialog sets sm:max-w-sm itself, so the override needs the same breakpoint. */}
      <DialogContent className="sm:max-w-3xl">
        <DialogHeader>
          <DialogTitle>New requisition {reference}</DialogTitle>
          <DialogDescription>
            What the kitchen needs and why. It goes to someone else for approval
            once submitted.
          </DialogDescription>
        </DialogHeader>

        <div className="space-y-4">
          <div className="grid gap-4 sm:grid-cols-3">
            <div className="space-y-2">
              <Label htmlFor="req-cc">Business unit</Label>
              <select
                id="req-cc"
                className="h-9 w-full rounded-md border bg-transparent px-3 text-sm"
                value={businessUnitId}
                onChange={(e) => setBusinessUnitId(e.target.value)}
              >
                {liveUnits.length === 0 && <option value="">No open unit to charge this to</option>}
                {liveUnits.map((c) => (
                  <option key={c.id} value={c.id}>
                    {c.name}
                  </option>
                ))}
              </select>
            </div>
            <div className="space-y-2">
              <Label htmlFor="req-needed">Needed by</Label>
              <Input
                id="req-needed"
                type="date"
                value={neededBy}
                onChange={(e) => setNeededBy(e.target.value)}
              />
            </div>
          </div>

          <div className="rounded-lg border p-3">
            <div className="grid gap-3 sm:grid-cols-2">
              <div className="space-y-2">
                <Label htmlFor="req-by-supplier">Order from a supplier</Label>
                <select
                  id="req-by-supplier"
                  className="h-9 w-full rounded-md border bg-transparent px-3 text-sm"
                  value={bySupplier}
                  onChange={(e) => setBySupplier(e.target.value)}
                >
                  <option value="">Any supplier</option>
                  {suppliers.map((sup) => (
                    <option key={sup.id} value={sup.id}>
                      {sup.name}
                    </option>
                  ))}
                </select>
              </div>
              <div className="space-y-2">
                <Label htmlFor="req-by-category">Order a category</Label>
                <select
                  id="req-by-category"
                  className="h-9 w-full rounded-md border bg-transparent px-3 text-sm"
                  value={byCategory}
                  onChange={(e) => setByCategory(e.target.value)}
                >
                  <option value="">Any category</option>
                  {categories.map((c) => (
                    <option key={c} value={c}>
                      {c}
                    </option>
                  ))}
                </select>
              </div>
            </div>

            <div className="mt-3 flex flex-wrap items-center justify-between gap-2">
              <p className="text-xs text-muted-foreground">
                {bySupplier || byCategory
                  ? `${choosable.length} ingredient${choosable.length === 1 ? "" : "s"} to choose from`
                  : "Narrow the list, or pick any ingredient by name below."}
                {short.length > 0 && (
                  <>
                    {" — "}
                    <span className="text-status-warning">
                      {short.length} at or below the reorder point
                    </span>
                  </>
                )}
              </p>
              {short.length > 0 && (
                <Button size="sm" variant="outline" onClick={addShortfalls}>
                  <Plus className="size-4" />
                  Add the {short.length} that need ordering
                </Button>
              )}
            </div>
          </div>

          <div className="space-y-2">
            <Label>Lines</Label>
            <div className="space-y-2">
              {rows.map((r, i) => (
                <div key={i} className="grid grid-cols-[1fr_5rem_4rem_7rem_2rem] gap-2">
                  <select
                    className="h-9 rounded-md border bg-transparent px-2 text-sm"
                    aria-label={`Ingredient on line ${i + 1}`}
                    value={r.productId}
                    onChange={(e) => {
                      const p = products.find((x) => x.id === e.target.value);
                      setRow(i, {
                        productId: e.target.value,
                        unit: p?.packing.totalUnit ?? r.unit,
                        price: p?.cost.grossPricePerUnit ?? r.price,
                      });
                    }}
                  >
                    <option value="">Choose an ingredient</option>
                    {/*
                      * Every active ingredient the filter allows, not a slice
                      * of them. A native select handles a thousand options and
                      * supports type-ahead; truncating the list silently would
                      * mean an ingredient simply cannot be requested.
                      *
                      * A line already chosen stays listed even when the filter
                      * would now exclude it, or changing the supplier after
                      * building half a requisition blanks the rows above.
                      */}
                    {choosable
                      .concat(
                        r.productId && !choosable.some((p) => p.id === r.productId)
                          ? products.filter((p) => p.id === r.productId)
                          : [],
                      )
                      .map((p) => (
                        <option key={p.id} value={p.id}>
                          {p.name}
                        </option>
                      ))}
                  </select>
                  <Input
                    type="number"
                    min="0"
                    step="any"
                    aria-label={`Quantity on line ${i + 1}`}
                    value={r.quantity}
                    onChange={(e) => setRow(i, { quantity: e.target.value })}
                  />
                  <Input
                    aria-label={`Unit on line ${i + 1}`}
                    value={r.unit}
                    onChange={(e) => setRow(i, { unit: e.target.value })}
                  />
                  <Input
                    type="number"
                    min="0"
                    step="any"
                    aria-label={`Estimated price on line ${i + 1}`}
                    value={r.price}
                    onChange={(e) => setRow(i, { price: e.target.value })}
                  />
                  <Button
                    size="sm"
                    variant="ghost"
                    aria-label={`Remove line ${i + 1}`}
                    onClick={() => setRows((rs) => rs.filter((_, j) => j !== i))}
                  >
                    <Trash2 className="size-4" />
                  </Button>
                </div>
              ))}
            </div>
            <Button
              size="sm"
              variant="outline"
              onClick={() =>
                setRows((rs) => [...rs, { productId: "", quantity: "", unit: "KG", price: "" }])
              }
            >
              <Plus className="size-4" />
              Add a line
            </Button>
          </div>

          <div className="space-y-2">
            <Label htmlFor="req-why">Justification</Label>
            <Textarea
              id="req-why"
              rows={2}
              value={justification}
              onChange={(e) => setJustification(e.target.value)}
              placeholder="Why this is needed"
            />
          </div>

          <p className="text-sm text-muted-foreground">
            Estimated total <CurrencyDisplay value={total.toFixed(2)} />
          </p>
        </div>

        <DialogFooter>
          <Button variant="outline" onClick={onClose} disabled={busy}>
            Cancel
          </Button>
          <Button onClick={() => void submit()} disabled={!valid || busy}>
            Create draft
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}

function DecideDialog({
  requisition,
  policies,
  me,
  onClose,
  onDone,
}: {
  requisition: Requisition;
  policies: ApprovalPolicy[];
  me: { email: string | null; role: OrgRole };
  onClose: () => void;
  onDone: () => void | Promise<void>;
}) {
  const [comment, setComment] = useState("");
  const [busy, setBusy] = useState(false);

  const verdict = canApprove(
    {
      status: requisition.status,
      totalAmount: requisition.totalAmount,
      requestedById: requisition.requestedById,
      requestedByEmail: requisition.requestedByEmail,
    },
    { id: null, email: me.email, role: me.role },
    "REQUISITION",
    policies,
  );

  async function decide(action: "APPROVED" | "REJECTED") {
    setBusy(true);
    try {
      await recordApproval("REQUISITION", requisition.id, action, comment.trim() || null);
      await setRequisitionStatus(
        requisition.id,
        action === "APPROVED" ? "APPROVED" : "REJECTED",
      );
      toast.success(
        `${requisition.reference} ${action === "APPROVED" ? "approved" : "rejected"}`,
      );
      await onDone();
    } catch (err) {
      // The database speaks policy here; show it as written.
      toast.error("Refused", {
        description: err instanceof Error ? err.message : String(err),
      });
    } finally {
      setBusy(false);
    }
  }

  return (
    <Dialog open onOpenChange={(o) => !o && onClose()}>
      <DialogContent>
        <DialogHeader>
          <DialogTitle>{requisition.reference}</DialogTitle>
          <DialogDescription>
            Raised by {requisition.requestedByEmail ?? "someone"} for{" "}
            <CurrencyDisplay value={requisition.totalAmount} />
            {verdict.requiredRole && `, needing the ${verdict.requiredRole} role`}.
          </DialogDescription>
        </DialogHeader>

        <div className="space-y-4">
          {requisition.justification && (
            <p className="text-sm text-muted-foreground">
              {requisition.justification}
            </p>
          )}
          <div className="max-h-48 overflow-y-auto rounded-lg border">
            <Table>
              <TableHeader>
                <TableRow>
                  <TableHead>Item</TableHead>
                  <TableHead className="text-right">Qty</TableHead>
                  <TableHead className="text-right">Est. total</TableHead>
                </TableRow>
              </TableHeader>
              <TableBody>
                {requisition.lines.map((l) => (
                  <TableRow key={l.id}>
                    <TableCell>{l.description ?? "—"}</TableCell>
                    <TableCell className="text-right tabular-nums">
                      {l.quantity} {l.unit}
                    </TableCell>
                    <TableCell className="text-right tabular-nums">
                      <CurrencyDisplay value={l.lineTotal} />
                    </TableCell>
                  </TableRow>
                ))}
              </TableBody>
            </Table>
          </div>

          {!verdict.allowed && (
            <p className="rounded-lg border border-status-warning bg-status-warning-soft p-3 text-sm">
              {verdict.reason}
            </p>
          )}

          <div className="space-y-2">
            <Label htmlFor="decide-comment">Comment</Label>
            <Textarea
              id="decide-comment"
              rows={2}
              value={comment}
              onChange={(e) => setComment(e.target.value)}
              placeholder="Required when rejecting"
            />
          </div>
        </div>

        <DialogFooter>
          <Button variant="outline" onClick={onClose} disabled={busy}>
            Cancel
          </Button>
          <Button
            variant="outline"
            onClick={() => void decide("REJECTED")}
            disabled={busy || comment.trim() === ""}
          >
            <X className="size-4" />
            Reject
          </Button>
          <Button
            onClick={() => void decide("APPROVED")}
            disabled={busy || !verdict.allowed}
          >
            <Check className="size-4" />
            Approve
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}

function RaiseOrdersDialog({
  requisition,
  suppliers,
  existingReferences,
  onClose,
  onDone,
}: {
  requisition: Requisition;
  suppliers: Supplier[];
  existingReferences: string[];
  onClose: () => void;
  onDone: () => void | Promise<void>;
}) {
  const [busy, setBusy] = useState(false);
  const drafts = useMemo(
    () =>
      draftOrdersFrom(
        requisition.lines.map((l) => ({
          id: l.id,
          productId: l.productId,
          description: l.description,
          quantity: l.quantity,
          unit: l.unit,
          estimatedUnitPrice: l.estimatedUnitPrice,
          suggestedSupplierId: l.suggestedSupplierId,
        })),
      ),
    [requisition],
  );

  const orderable = drafts.filter((d) => d.supplierId !== null);
  const unassigned = drafts.find((d) => d.supplierId === null);


  async function raise() {
    setBusy(true);
    try {
      let refs = [...existingReferences];
      for (const draft of orderable) {
        /*
         * Left empty on purpose: the database numbers the order.
         *
         * It takes the next number in its unit's own daily sequence, so a
         * requisition split across three suppliers becomes 001, 002 and 003.
         * Working that out here would race with anybody else ordering for the
         * same unit, and would be overwritten regardless.
         */
        const reference = "";
        refs = [...refs, reference];
        await createPurchaseOrder({
          reference,
          supplierId: draft.supplierId!,
          requisitionId: requisition.id,
          businessUnitId: requisition.businessUnitId,
          expectedOn: requisition.neededBy,
          taxPercent: DEFAULT_TAX_PERCENT,
          lines: draft.lines.map((l) => ({
            productId: l.productId,
            description: l.description,
            quantity: l.quantity,
            unit: l.unit,
            unitPrice: l.estimatedUnitPrice,
          })),
        });
      }
      await setRequisitionStatus(requisition.id, "ORDERED");
      toast.success(
        `${orderable.length} purchase order${orderable.length === 1 ? "" : "s"} raised`,
      );
      await onDone();
    } catch (err) {
      toast.error("Could not raise the orders", {
        description: err instanceof Error ? err.message : String(err),
      });
    } finally {
      setBusy(false);
    }
  }

  return (
    <Dialog open onOpenChange={(o) => !o && onClose()}>
      <DialogContent>
        <DialogHeader>
          <DialogTitle>Raise orders for {requisition.reference}</DialogTitle>
          <DialogDescription>
            A requisition is a list of what is needed; an order is a contract
            with one company, so it splits by supplier.
          </DialogDescription>
        </DialogHeader>

        <div className="space-y-3">
          {orderable.map((d) => (
            <div
              key={d.supplierId}
              className="flex items-center justify-between rounded-lg border p-3 text-sm"
            >
              <span className="font-medium">
                {suppliers.find((s) => s.id === d.supplierId)?.name ?? "Unknown"}
              </span>
              <span className="text-muted-foreground">
                {d.lines.length} line{d.lines.length === 1 ? "" : "s"},{" "}
                <CurrencyDisplay value={d.subtotal} /> net
              </span>
            </div>
          ))}

          {unassigned && (
            <div className="rounded-lg border border-status-warning bg-status-warning-soft p-3 text-sm">
              {unassigned.lines.length} line
              {unassigned.lines.length === 1 ? "" : "s"} have no supplier and will
              not be ordered. Set a supplier on those ingredients first.
            </div>
          )}

          <p className="text-xs text-muted-foreground">
            VAT is applied at {DEFAULT_TAX_PERCENT}%. Most EU member states
            reduce the rate on food, so check this before sending.
          </p>
        </div>

        <DialogFooter>
          <Button variant="outline" onClick={onClose} disabled={busy}>
            Cancel
          </Button>
          <Button
            onClick={() => void raise()}
            disabled={busy || orderable.length === 0}
          >
            Raise {orderable.length} order{orderable.length === 1 ? "" : "s"}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
