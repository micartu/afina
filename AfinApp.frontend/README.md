# Afina – Web Frontend

Next.js 15 (App Router) financial dashboard for the Afina .NET API service.
Authentication is handled by Keycloak through Auth.js (next-auth v5).

## What it does

- **`/login`** – the only public page. Sign in via Keycloak.
- **`/dashboard`** – requires a session. Shows *all* of the user's transactions in a
  table (date, description, account, category, type, amount) with an income /
  expense / balance footer.
- **Filter button** above the table opens a panel to narrow data by:
  - a **date range** (`from` / `to`), plus "This month" / "Last 30 days" shortcuts
  - an **account** (transfers are matched on both source and target account)
  - filters can be combined; "Clear filters" resets them.

## Data flow

```
Browser ──(Auth.js session access token)──► Next.js client components
        ──Bearer token──► AfinApp.ApiService (Carter endpoints, Keycloak JWT auth)
```

| UI data      | API endpoint                         |
| ------------ | ------------------------------------ |
| Transactions | `GET /api/transactions`              |
| Accounts     | `GET /api/accounts`                  |
| Categories   | `GET /api/categories`                |

Filtering happens client-side over the full transaction list returned by the API,
so it works without any API changes. The `API` on 401 refreshes the session token
and retries once.

Key modules:

- `src/lib/api/types.ts` – DTOs mirroring the API responses
- `src/lib/api/api-client.ts` – fetch wrapper with auth + 401 retry
- `src/lib/api/finance.ts` – typed endpoint calls
- `src/lib/transactions.ts` – filtering, sorting, formatting helpers
- `src/components/transactions/*` – table, filter panel, data view

## Environment

`.env.local` (values are also injected by the Aspire AppHost):

```env
APISERVICE_HTTP=http://localhost:5455           # server-side API base URL
NEXT_PUBLIC_APISERVICE_HTTP=http://localhost:5455  # browser-side API base URL
WEB_FRONTEND_CORS=http://localhost:3000         # consumed by the API's CORS policy
KEYCLOAK_URL=http://localhost:8080
KEYCLOAK_REALM=afinapp
KEYCLOAK_CLIENT_ID=webfrontend
KEYCLOAK_CLIENT_SECRET=...
AUTH_SECRET=...
```

`APISERVICE_HTTP` is not a `NEXT_PUBLIC_*` variable, so the browser falls back to
`NEXT_PUBLIC_APISERVICE_HTTP` and then to `http://localhost:5455`.

## Running

```bash
npm install
npm run dev         # http://localhost:3000
```

Or run the whole stack (Postgres, Keycloak, worker, API, this frontend) with Aspire:

```bash
dotnet run --project ../AfinApp.AppHost
```

Other scripts: `npm run build`, `npm run typecheck`, `npm run lint`.
