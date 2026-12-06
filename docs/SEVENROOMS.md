# SevenRooms: what the partnership permits (P3.1)

Checked 2026-12-06 against SevenRooms' own public pages only:

- https://api-docs.sevenrooms.com
- https://sevenrooms.com/partnership-opportunities/
- https://sevenrooms.com/en/platform/integrations-apis/

Nothing was scraped. No API was inferred from screenshots or third-party
sites.

## What is public

- **Access is by application.** The API documentation sits behind
  individually provisioned accounts. Existing integrators are pointed to
  api-integration-support@sevenrooms.com, and new ones to the partnership
  form. Submissions to the form are queued for review, and no criteria or
  timeline are stated.
- **Credentials.** The docs page says existing API credentials, permissions
  and integrations are unchanged by the move to gated docs. It does not
  describe the credential type.
- **POS integrations.** The integrations page says a POS integration gives
  operators order history, live spend and reports, and that bookings flow
  into SevenRooms' CRM. It does not say what a partner may read or write.

## What is not public

Everything a build needs is behind the partner login:

- resources and field names (reservations, guests, covers, visits, POS-linked
  spend);
- the authentication flow and scopes;
- whether webhooks exist, or polling only;
- rate limits;
- terms on storing, caching and using guest data.

Third-party sites make claims about endpoints and limits. They are not
SevenRooms and disagree with each other, so nothing here relies on them.

## Consequence

- **P3.2 (schema) is not built.** Guest data is personal data. A guest
  schema designed without the real field list and the partner's data terms
  would be a guess, and would have to be redone and re-reviewed for erasure.
- **P3.3 (adapter)** stays blocked.

**To unblock:** the owner applies through the partnership form, or asks
SevenRooms support for documentation access for this venue's account. The
questions to ask are:

1. the authentication model and scopes;
2. read and write access per resource;
3. webhooks;
4. rate limits;
5. data retention and use terms.

SevenRooms is not a room-status source. Room status belongs to a PMS (P4).
