# Frontend domain

Additions to the standards files, not replacements.

## Frontend

**Security**
- No `innerHTML`, `dangerouslySetInnerHTML`, `v-html`, or template-string DOM injection with data that isn't provably safe. User input into the DOM goes via `textContent` or framework-escaped bindings.
- `target="_blank"` carries `rel="noopener noreferrer"`.
- No secret, API key, or privileged token in client code, bundle, or local storage; tokens in the least-durable store that works.
- Auth state on the client is a UX hint only — never the enforcement point.
- URL and `postMessage` data validated; origin checked on message handlers.
- CSP compatibility: no new inline script/style or external host that the policy doesn't allow.

**Accessibility**
- Semantic elements before ARIA; ARIA only where semantics can't express it, and correct when used.
- Every interactive element keyboard-reachable and operable, with a visible focus indicator.
- Focus managed on route change, dialog open/close (trapped, restored on close), and dynamic content insertion.
- Labels tied to inputs; error messages programmatically associated and announced.
- Colour contrast sufficient and never the sole carrier of meaning.
- Images have meaningful `alt` (or empty `alt` when decorative); media has captions.
- Motion respects `prefers-reduced-motion`.

**State and data**
- No derived state stored where it can drift from its source.
- Loading, empty, error, and partial states all handled — not just the happy path.
- Race conditions between concurrent requests; stale response overwriting fresher state; requests cancelled on unmount or navigation.
- Effects have correct dependencies and cleanup; no subscription, timer, or listener left behind.
- Client-side cache invalidation on mutation.

**Rendering and performance**
- No unnecessary re-render of large subtrees; expensive computation memoised only where it's actually expensive.
- Long lists virtualised; images sized, lazy-loaded, and served in a modern format.
- Bundle impact of any new dependency considered; code-split on route where it matters.
- Layout shift avoided (reserved space for async content); no blocking resource on the critical path.

**Robustness and UX correctness**
- Forms: validation messages, disabled state during submit, double-submit prevention.
- Responsive behaviour at small widths and at large zoom; no horizontal page scroll.
- Text externalised where the project is localised; no concatenated sentences; date, number, and currency formatting locale-aware.
- Works with the back button, deep links, and refresh.

---

