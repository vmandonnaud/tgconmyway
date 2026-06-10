# DNS, domains & hosting

## Purpose

Where OMW's production domain lives, how to edit DNS, and how the app is hosted.
Read before changing any DNS record or debugging the custom domain / its
certificate.

---

## Where DNS lives

- **Production domain:** `theglobalcall.org` (the app is served at
  `app.theglobalcall.org`).
- **Registrar + DNS editor:** **Squarespace Domains** UI —
  <https://account.squarespace.com/domains> → `theglobalcall.org` → **DNS** →
  **Custom records**. (The domain came from Google Domains, acquired by
  Squarespace.)
- **Authoritative nameservers:** the `ns-cloud-a[1-4].googledomains.com.` pool —
  Google-Domains-legacy, now operated on behalf of Squarespace-migrated
  customers. The SOA hostmaster looks like Cloud DNS but is **not** a user-facing
  zone.
- **There is no user-owned GCP Cloud DNS zone for this domain** — a scan of all
  accessible GCP projects found zero managed zones. So `gcloud dns
  record-sets …` cannot edit it; edits go through the Squarespace UI (or a
  Squarespace Domains API token, which is not set up).

---

## Records — what's there and what NOT to touch

**Pre-existing apex records (do NOT modify):**

- `A @` and `A www` → the Canva-hosted landing page ("The Global Call" NGO site).
- `MX @` → Google Workspace email delivery (`aspmx.l.google.com` + alts).
- `TXT @` → Google Workspace + Canva domain-verification records (values live in
  the registrar; treat as opaque — do not delete or rewrite).

**Records added for OMW:**

- `CNAME app → omw-ec087.web.app.` (TTL 30 min) — Firebase Hosting for
  `app.theglobalcall.org`.
- `TXT _acme-challenge.app` — a Firebase-managed ACME DNS-01 challenge record.
  Safe to leave in place (Firebase may re-issue); the value is managed by
  Firebase.

---

## Hosting & certificate

- `app.theglobalcall.org` is served by **Firebase Hosting** on `omw-ec087`.
- **Certificate issuer:** Google Trust Services (Firebase Hosting moved custom
  domains off Let's Encrypt to GTS). Auto-renewed by Firebase ~30 days before
  expiry — no manual action needed.

---

## App Store Connect metadata points at this domain

| Metadata file | Value |
|---|---|
| `ios/fastlane/metadata/en-US/privacy_url.txt` | `https://app.theglobalcall.org/legal/privacy` |
| `ios/fastlane/metadata/en-US/support_url.txt` | `https://app.theglobalcall.org/support` |
| `ios/fastlane/metadata/en-US/marketing_url.txt` | `https://theglobalcall.org` (Canva apex, untouched) |
| `ios/Runner/Runner{,.Release}.entitlements` | `applinks:app.theglobalcall.org` (Universal Links) |

---

## If you ever need API-level DNS automation

Not urgent — manual Squarespace edits are fine for infrequent changes. To move to
a user-owned Cloud DNS zone:

1. `gcloud dns managed-zones create theglobalcall-org --dns-name=theglobalcall.org. --project=omw-ec087`.
2. Mirror every existing record (A ×2, MX, the verification TXTs, the OMW CNAME +
   ACME TXT) into the zone.
3. In Squarespace → Domain → Advanced → "Use custom nameservers", paste the four
   `ns-cloud-<letter>N.googledomains.com` hosts that
   `gcloud dns managed-zones describe theglobalcall-org` prints.
4. Wait ~4–48 h for the NS TTL to expire on resolvers.
5. The Squarespace-side records become cosmetic; future edits become
   `gcloud dns record-sets …`. Email (MX) and the Canva apex keep working because
   the records are mirrored.
