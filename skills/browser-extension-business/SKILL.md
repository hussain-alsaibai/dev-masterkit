---
name: browser-extension-business
description: Evaluate legitimate paid browser extension ideas, validate demand, design a small MVP, and compare software or service alternatives.
user-invocable: true
---

# Browser extension business

Use this when the user asks how to earn from a useful browser extension or adjacent small software product. Frame each idea around the buyer's current task, measurable benefit, realistic distribution, and cost to support it.

For the researched shortlist, the chosen CSV pilot, and implementation sources, open `{baseDir}/references/extension-shortlist-2026-12-05.md`. Recheck prices before quoting them.

## Start with the owner's inputs

Ask for an audience the owner can reach, one or two real workflow examples with private data removed, a validation budget, and a support time limit. Use one distribution channel for the first test. Keep a paid pilot small enough to deliver and assess before adding another product.

## Validate before building

1. Pick a narrow audience the owner can reach and a recurring task they already perform. Ask about the last time they did it, how often it occurs, what it costs today, and whether they can approve a purchase.
2. Compare a few genuine alternatives and their current prices using primary sources. Note the date. Label estimates and distinguish observed demand, stated interest, and payments.
3. Prototype one outcome with synthetic inputs. Offer a paid pilot for a business workflow or a small one-time purchase for a local utility. Agree on a time limit and success test with the owner. Treat repeat use and actual payments as evidence for additional work.
4. Calculate contribution per customer from price less payment fees, refunds, hosting or API cost, and support time. Track fixed costs separately and use them to calculate break-even. Recheck actual fees and seller eligibility before choosing checkout.

## Choose a product and prove it works

- Use a browser extension when value depends on the current tab, selected text, or a workflow users already perform in the browser. Pick one purpose and request the smallest permissions. For Chrome, use Manifest V3 and package the executable code with the extension.
- Use a small web app or CLI when users can paste or upload an export and browser-wide access adds little. Use a paid implementation service when buyers need workflows tailored to their team. Turn repeated, repeatable pieces into a product after pilots validate demand.
- Keep processing local when practical. Put the permission rationale, data handling, and pricing in plain language. Use a supported checkout and keep payment credentials outside the extension.
- Smoke-test install, the first useful action, empty and invalid inputs, update, paid access if implemented, and uninstall. Verify behavior with denied permissions and synthetic data. Check current store disclosures and packaging rules before submitting.

## Deliver an owner decision

For each candidate give one buyer, one workflow, one way to reach that buyer, an MVP, a price hypothesis, and the next validation action. For a selected idea, include what would justify continuing, pausing, or choosing the simpler product surface.

Research and draft in the workspace. Treat outreach, public publishing, purchases, checkout activation, and submission as separate actions that require the owner's authorization. Use customer data only with permission and for the disclosed feature.

## Sources to check at launch

- [Chrome Web Store policies](https://developer.chrome.com/docs/webstore/program-policies/policies)
- [Chrome Web Store registration](https://developer.chrome.com/docs/webstore/register)
- [Microsoft Edge extension registration](https://learn.microsoft.com/en-us/microsoft-edge/extensions-chromium/publish/create-dev-account)
- [Mozilla Add-on Policies](https://extensionworkshop.com/documentation/publish/add-on-policies/)
- [Y Combinator on finding the first customers](https://www.ycombinator.com/library/SF-how-to-get-your-first-10-customers)
- [Rob Walling on starting with one small product](https://robwalling.com/essays/2015/03/26/the-stair-step-method-of-bootstrapping)
