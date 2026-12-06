// Screen layouts (0143): a person's own, else their role's default.
import { requireSupabase } from "@/lib/supabase";
import { fail } from "./_shared";
import type { Surface } from "@/engine/screen-layout";
import type { OrgRole } from "@/stores/auth-store";

export interface SavedLayout {
  items: string[];
  source: "PERSON" | "ROLE";
}

export async function fetchMyLayout(surface: Surface): Promise<SavedLayout | null> {
  const { data, error } = await requireSupabase().rpc("my_screen_layout", { p_surface: surface });
  if (error) fail("fetchMyLayout", error);
  const row = (data ?? [])[0] as { items: string[]; source: "PERSON" | "ROLE" } | undefined;
  return row ? { items: row.items ?? [], source: row.source } : null;
}

export async function saveMyLayout(surface: Surface, items: string[]): Promise<void> {
  const { error } = await requireSupabase().rpc("save_my_screen_layout", {
    p_surface: surface, p_items: items,
  });
  if (error) fail("saveMyLayout", error);
}

export async function saveRoleLayout(surface: Surface, role: OrgRole, items: string[]): Promise<void> {
  const { error } = await requireSupabase().rpc("save_role_screen_layout", {
    p_surface: surface, p_role: role, p_items: items,
  });
  if (error) fail("saveRoleLayout", error);
}

/** Drop the caller's own layout, so their role's default (or the app's) applies. */
export async function resetMyLayout(surface: Surface): Promise<void> {
  const db = requireSupabase();
  const { data: auth } = await db.auth.getUser();
  const { error } = await db
    .from("screen_layouts")
    .delete()
    .eq("surface", surface)
    .eq("user_id", auth.user?.id ?? "");
  if (error) fail("resetMyLayout", error);
}
