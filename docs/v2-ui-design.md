# v2 UI design record

## Objective

Make a finance operator's daily checks legible before making them pretty: one denominator for the rent KPIs, a visible reconciliation statement, and human-only decisions for invoice issuance and anomalies.

## Reference and implementation choices

- Visual reference created for this preview: `/Users/kazaf/.codex/generated_images/019fd5d2-fc67-76f1-b811-879caf9888bf/exec-1b08f1e9-910f-4efb-b86e-19c4cc4f7998.png`.
- The implementation uses a navy workspace rail, a white operational canvas, semantic status colours, four equal KPI cards, compact tables with frozen identity columns, and a 44px minimum target for navigation and primary controls.
- The UI UX skill's local lookup script was unavailable in this workspace, so the semantic colour, responsive layout, focus, and motion rules were applied directly.
- A Uiverse Galaxy form candidate was reviewed but not copied: its demo-specific neon/neumorphic styling did not suit a high-density financial review screen. Native labelled controls with focus-visible treatment were used instead.

## Responsive and accessibility acceptance checks

- Desktop: the four KPI values remain readable without clipping.
- Mobile at 375px: no horizontal page overflow; navigation collapses behind the menu control.
- Keyboard: a skip link, current-page navigation state, visible focus, labelled controls, and reduced-motion fallback are present.
- Tables retain the index and reference columns when horizontally scrolled.
