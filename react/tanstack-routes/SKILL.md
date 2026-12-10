---
name: tanstack-routes
description: Use when adding, moving, renaming or removing a route, page or layout in a TanStack Router or TanStack Start app. Defines where route files, pages, layouts and their components live, how file-based routes are named and nested, and how a page reads params, search and loader data. Route files only wire a page in; the UI lives in src/pages.
argument-hint: <route path or page name> [--layout] [--replace <old route>]
---

# TanStack Routes

**Invoke:** `/tanstack-routes` when asked to add, move, rename or remove a route, page or layout, or when a route file contains UI that should live elsewhere.

A route file says *where* a page is and *what it needs before it shows*. It never says *what the page looks like*. The look lives in a page folder and is built from shared components.

## The three places

1. **`src/routes/`** is router wiring only. A route file holds the path, `beforeLoad` (auth guard, context), `loader`, `validateSearch`, `head`, `pendingComponent`, `errorComponent`, and `component: <Name>Page`. It has no JSX other than that reference, no class names and no markup.
2. **`src/pages/<name>/`** is one folder per page or layout:
   - `<name>-page.tsx` is the page, exported as `<Name>Page` (`people-page.tsx` exports `PeoplePage`). A layout is `<name>-layout.tsx`, exported as `<Name>Layout`.
   - `components/` holds the pieces used only by this page or layout, built from the two tiers below (tier 3 of `create-component`).
3. **`src/components/`** (shared) and **`src/components/ui/`** (primitives) are used by more than one page. How to build them is the job of `create-component`.

A page never imports from another page's folder. If two pages need a piece, move it to `src/components/`.

**Layouts live in a page folder too.** The app shell is `src/pages/app/app-layout.tsx`, and the sidebar, top bar and breadcrumb it uses are in `src/pages/app/components/`. A piece the shell shares with other places moves to `src/components/`.

## Naming

- File and folder names are lowercase kebab-case: `morning-briefing/`, `person-card.tsx`. No camelCase, no PascalCase file names.
- **Nesting is done with folders, never with dotted file names.** `routes/_app/people/index.tsx`, not `routes/_app.people.index.tsx`. A dot in a file name is allowed only where it is part of the extension.
- In a folder:
  - `route.tsx` is the route of the folder itself: a layout, or the parent that its children render inside.
  - `index.tsx` is the page at exactly that path.
- A dynamic segment is a file or folder named `$personId`. A catch-all is `$.tsx`.
- A **pathless layout** is a folder that starts with `_`, such as `_app/`. It adds a layout and a guard and does not change the URL.
- A folder in parentheses, such as `(marketing)/`, groups files for order only. It changes neither the URL nor the layout.
- A file or folder starting with `-` is ignored by the router. Do not put pages there; use it for nothing, or for a tiny test helper.
- `routeTree.gen.ts` is generated. Never edit it. Commit it if the project commits it.

## Shapes

A page route:

```tsx
// src/routes/_app/people/index.tsx
import { createFileRoute } from '@tanstack/react-router'
import { PeoplePage } from '#/pages/people/people-page'

export const Route = createFileRoute('/_app/people/')({
  component: PeoplePage,
})
```

A layout route (the guard lives here):

```tsx
// src/routes/_app/route.tsx
import { createFileRoute, redirect } from '@tanstack/react-router'
import { AppLayout } from '#/pages/app/app-layout'

export const Route = createFileRoute('/_app')({
  beforeLoad: ({ context, location }) => {
    if (!context.session) {
      throw redirect({ to: '/sign-in', search: { redirect: location.href } })
    }
  },
  component: AppLayout,
})
```

The layout component renders its frame and an `<Outlet />` where the child page goes:

```tsx
// src/pages/app/app-layout.tsx
import { Outlet } from '@tanstack/react-router'
import { Sidebar } from './components/sidebar'
import { TopBar } from './components/top-bar'

export function AppLayout() {
  return (
    <div className="app">
      <Sidebar />
      <div className="main-col">
        <TopBar />
        <main className="main-scroll">
          <Outlet />
        </main>
      </div>
    </div>
  )
}
```

## Reading route data inside a page

Do not import the route file from the page: the route imports the page, so that would be a cycle. Use `getRouteApi` with the route's id:

```tsx
// src/pages/people/person-page.tsx
import { getRouteApi } from '@tanstack/react-router'

const route = getRouteApi('/_app/people/$personId')

export function PersonPage() {
  const { personId } = route.useParams()
  const person = route.useLoaderData()
  // ...
}
```

A page that several routes render takes what it needs as props, and each route passes them in a thin wrapper component only when the page cannot use `getRouteApi`.

Data fetching follows `api-query-integration`: query options in the API layer, `loader` in the route, `useQuery` or `useSuspenseQuery` in the page.

## Procedure

1. **Add a page.**
   1. Create `src/pages/<name>/<name>-page.tsx` and its `components/` folder if it has page-only pieces.
   2. Create the route file in `src/routes/` at the path that matches the URL, using folders and `index.tsx`.
   3. Fill the route file as in the shapes above. Run the dev server or the generator so the route tree updates.
2. **Add a layout.** Create `src/pages/<name>/<name>-layout.tsx` with an `<Outlet />`. Create `src/routes/<_folder>/route.tsx` for it, with the guard in `beforeLoad`. Move the child routes into the folder.
3. **Replace or move a route.** Move the route file, update every `Link`, `redirect` and `navigate` that points to it (the route tree types point them out), and delete the page folder that is no longer used. Where people may have saved the old URL, keep a route at the old path that only redirects.
4. **Pull UI out of an existing route file.** Move the JSX to `src/pages/<name>/<name>-page.tsx`, the page-only pieces to its `components/`, anything used twice to `src/components/`, and leave only the wiring in the route file.
5. **Never create a component, helper or style in `src/routes/`.** Every file there is a route.

## Checklist

- [ ] Every route file is wiring only: no markup, no class names, only a page or layout reference.
- [ ] Page and layout code is in `src/pages/<name>/`, its own pieces in `components/` beside it.
- [ ] No dotted nesting in file names; folders with `route.tsx` and `index.tsx` instead.
- [ ] All names are lowercase kebab-case.
- [ ] A page does not import from another page.
- [ ] The typecheck, lint and build pass, and the route tree regenerated without hand edits.
- [ ] The new URL was opened in a browser, and signed-out access to a guarded route redirects.
