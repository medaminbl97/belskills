---
name: api-query-integration
description: 'Use when adding or changing backend API integration in this app: generate or consume OpenAPI clients, create React Query query functions and options, define query keys, validate API data, or load API data in routes, also when the calls run inside TanStack Start server functions so the access token stays on the server.'
---

# API and React Query Integration

## When to Use

- Add or update a backend endpoint integration.
- Generate or consume the typed client from an OpenAPI specification.
- Add React Query data fetching, query keys, caching, or route-level loading.
- Replace a temporary Directus data source with a real backend endpoint.
- Call a backend that needs the signed-in person's token, from a TanStack Start app that must not expose that token to the browser (see Server-function variant).

## Repository Architecture

- `openapi-ts.config.ts` configures `@hey-api/openapi-ts`. Generated client, SDK, types, and Zod files live in `src/api/generated/`; do not edit generated files by hand.
- `OPENAPI_INPUT` can override the default OpenAPI URL. Regenerate with `npm run api:generate`.
- The generated client reads its base URL from `src/api/runtime-config.ts`, which uses `VITE_API_BASE_URL` and falls back to the local Directus URL.
- Keep endpoint-specific API code under `src/api/collections/<domain>/`. Existing examples separate `queries.ts`, `constants.ts`, `types.ts`, `utils.ts`, and schemas by concern.
- `src/api/directus-query.ts` is explicitly a temporary Directus adapter. Do not copy its custom query serialization into new integrations unless the endpoint actually requires that Directus-specific behavior.
- `src/integration/tanstack-query.ts` owns the shared `QueryClient` and its defaults.

## Procedure

1. **Inspect the contract and nearby patterns.** Find the endpoint in the configured OpenAPI spec and inspect the generated operation and types in `src/api/generated/`. Check the closest domain's API files and callers before adding structure.
2. **Generate types when the contract changed.** Set `OPENAPI_INPUT` if needed and run `npm run api:generate`. Never patch files in `src/api/generated/`; fix the source spec or generator configuration instead.
3. **Implement a typed request function.** Keep transport and response mapping/validation in the API domain layer, not in a React component. Call the generated operation and pass the supplied `AbortSignal` through. Set `throwOnError: true` so failed requests reject instead of becoming success-shaped results.
4. **Validate and map untrusted response data.** Reuse generated types and existing domain schemas where possible. If the application needs a stronger or transformed shape, parse/map it explicitly and throw a useful error when required data is malformed. Avoid silently returning empty/default data for failed or invalid responses.
5. **Export query keys and `queryOptions`.** Follow the existing `featureKeys` and `translationKeys` patterns in `src/api/collections/*/queries.ts`. Use stable, parameterized key factories for distinct inputs, and build options with TanStack Query's `queryOptions`. The query function should accept the context's `signal` and pass it to the request function. Set a per-query `staleTime` only when its freshness requirement differs from the shared defaults.
6. **Consume the options consistently.**
   - In React components, use the exported options with `useQuery`.
   - For route/bootstrap loading or non-React callers, use the shared `queryClient` from `src/integration/tanstack-query.ts`; existing code uses `queryClient.query(options)` and reads cached data with `getQueryData` when appropriate.
   - Keep query keys and options reusable at the API boundary rather than rebuilding them in callers.
7. **Verify the integration.** Run the relevant lint/type or build check available in the repository. For code generation, confirm the expected operation is exported and then check the consuming API module and callers.

## Server-function variant (the token stays on the server)

Use this instead of steps 3 to 6 when the API needs a bearer token the browser must not hold (OIDC session kept on the server, for example) or the app has a rule that the browser never calls the API. The generated SDK is used unchanged, but only inside `createServerFn` handlers. Everything else (generation, `src/api/generated/`, domain folders, key factories, `queryOptions`) follows the procedure above.

Layout (`src/api/`):

- `core-api.server.ts` (starts with `import '@tanstack/react-start/server-only'`): builds the generated client per request from the server-side connection (base URL, `Authorization`, tenant or similar headers). It sets a timeout and `redirect: 'error'`, turns every non-2xx answer into one error class that carries `status`, retries once on an "expired token" 401 after a refresh, and exports `coreApi((client) => sdkCall({ client, throwOnError: true, ... }))`. Pass `throwOnError: true` on each SDK call: with it only on the client config the result `data` is typed as possibly undefined.
- `collections/<domain>/server.ts`: one `createServerFn` per query, each calling `coreApi(...)`, mapping the DTO to the app's domain type and returning plain serializable data. Validate input with `.validator(...)` (check UUIDs and required fields). Turn a 404 into `null` when the page should show not-found; let every other error throw.
- `collections/<domain>/utils.ts`: pure DTO to domain mappers (no framework imports, so `node --test` can cover them), `types.ts` for re-exported generated types, `constants.ts` for page sizes.
- `collections/<domain>/queries.ts`: key factories and `queryOptions` whose `queryFn` calls the server function, not the SDK. The `signal` of the query context cannot cross the server function boundary, so do not try to pass it; the timeout in `core-api.server.ts` bounds the call instead.

Consuming:

- Route loaders: `context.queryClient.ensureQueryData(options)` for data that may be served from cache (lists, shell data); `fetchQuery(options)` for a detail page that must be fresh on every visit, because `ensureQueryData` returns stale cached data. Throw `notFound()` when the result is `null`.
- Components: `useSuspenseQuery(options)` so a list refreshes when its key is invalidated. A loader that only warms the cache does not update on invalidation.
- After a mutation or a finished run, `invalidateQueries` on the domain's `all` key so menus and lists refetch.
- Query client errors that carry `status` 401 can be handled in one place (for example dropping the cached session), so keep that field on the error class.

Verify: the generated operations are exported; the mappers have `node --test` tests; `core-api.server.ts` cannot be imported by plain Node (server-only, extensionless generated imports), so check it by a build and by one real call against a running API: sign in, load the list, open a detail, request an unknown id (not-found) and send a follow-up that mutates. Never return the token or a raw SDK response from a server function.

Example: `core/ui/src/api/` in the eOS repo (`core-api.server.ts`, `collections/conversations/`).

## Established Patterns

```ts
import { queryOptions } from '@tanstack/react-query'
import { readItemsFeatures } from '#/api/generated'

export const featureKeys = {
  all: ['features'] as const,
}

export const featuresQueryOptions = () =>
  queryOptions({
    queryKey: featureKeys.all,
    queryFn: ({ signal }) =>
      readItemsFeatures({
        signal,
        throwOnError: true,
      }),
  })
```

This is a shape example, not a complete response mapper: use the operation's actual generated input and response types, and return the application-facing data shape expected by consumers.

For parameterized data, include every input that changes the result in its key, as `translationKeys.byLanguage(language)` does. If an endpoint needs custom serialization, first confirm the requirement against the API contract; the custom serializer in `src/api/directus-query.ts` exists for Directus nested filters and is not a general-purpose default.

## Relevant Examples

- OpenAPI generator configuration: `openapi-ts.config.ts`
- Client runtime configuration: `src/api/runtime-config.ts`
- Query client defaults: `src/integration/tanstack-query.ts`
- Query keys and options: `src/api/collections/features/queries.ts`, `src/api/collections/translations/queries.ts`
- Generated-client request and Zod validation: `src/api/directus-query.ts`
- Route/bootstrap query use: `src/routes/__root.tsx`, `src/locales/load-translations.ts`
- Cached data access outside React: `src/utils/features.ts`
