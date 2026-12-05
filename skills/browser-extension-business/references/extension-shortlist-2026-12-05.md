# Browser extension shortlist and first paid pilot

Research checked December 5, 2026. Competitor prices are public observations. Pilot prices and targets are hypotheses to test with a buyer.

## 1. QuickBooks CSV preflight

**Buyer:** A bookkeeping firm that repeatedly prepares one troublesome bank or payment export for QuickBooks Online.

**Market evidence:** Intuit documents inconsistent formats and import problems. QBO Ready offers free browser-side CSV-to-QBO conversion, and ProperConvert offers paid local conversion. The service to test is setup for one specific recurring export, supported by an easy-to-audit preview.

**MVP:** A Chrome side panel opens a local CSV, previews the column mapping and invalid rows, shows row counts and signed totals, and exports a QuickBooks-ready CSV. Start with one input layout, one currency, and the three-column Date, Description, Amount format. Store mapping settings only. The buyer imports the result.

**Paid test:** BHD 25 once for setup of one mapping, a test import, and one follow-up reuse check. Track setup and support time alongside the time the buyer saves.

- [Intuit's global CSV requirements](https://quickbooks.intuit.com/learn-support/en-global/help-article/bank-transactions/format-csv-files-excel-bank-transactions-quickbooks/L4BjLWckq_ROW_en)
- [Intuit's import troubleshooting](https://quickbooks.intuit.com/learn-support/en-global/help-article/import-transactions/common-errors-importing-bank-transactions-using/L02IgW462_ROW_en)
- [QBO Ready](https://qboready.com/) and [ProperConvert](https://www.propersoft.net/)

## 2. Client-ready screenshot handoffs

**Buyer:** A small web agency that manually assembles screenshots and visible feedback for client review.

**Market evidence:** Jam has a free tier and lists Team at USD 14 per creator per month on annual billing. Marker.io lists Starter at USD 39 per month on annual billing or USD 59 billed monthly. A generic capture tool faces strong competition. Test a branded, reusable review packet for teams who deliver files.

**MVP:** On an authorized page, the reviewer clicks to capture what is visible, crops or redacts it, adds a note, and exports a named image and a printable or Markdown report. Use a synthetic staging page for testing. Capture only the screenshot and fields the reviewer chooses.

**Paid test:** BHD 35 for configuring one branded handoff template. Compare time to produce a review packet using the agency's current workflow and the prototype.

- [Jam pricing](https://jam.dev/pricing) and [Marker.io pricing](https://help.marker.io/en/articles/14625673-plans-and-pricing)
- [Chrome user-initiated tab access](https://developer.chrome.com/docs/extensions/develop/concepts/activeTab) and [Chrome Tabs API](https://developer.chrome.com/docs/extensions/reference/api/tabs)

## 3. Arabic and English support replies

**Buyer:** A small merchant that uses multiple desktop inboxes and repeatedly answers delivery, returns, or stock questions in both languages.

**Market evidence:** Text Blaze offers a free tier and lists Pro at USD 2.99 per month on annual billing. Shopify Inbox offers native quick replies. Test whether a merchant will pay for review and setup of a bilingual reply pack that can work across its inboxes.

**MVP:** A Chrome side panel with 15 approved replies in both languages, search, placeholder preview, right-to-left display, and a Copy button. The merchant reviews, pastes, and sends the reply.

**Paid test:** BHD 20 once for a batch of 15 paired templates. Use mock questions and validate repeat use with one merchant who works across two inboxes.

- [Text Blaze pricing](https://blaze.today/plans/) and [Shopify Inbox quick replies](https://help.shopify.com/en/manual/inbox/configure-inbox/quick-replies)
- [Chrome Side Panel API](https://developer.chrome.com/docs/extensions/reference/api/sidePanel) and [HTML text direction](https://developer.mozilla.org/en-US/docs/Web/HTML/Global_attributes/dir)

## First experiment — CSV preflight

1. Start with a warm introduction to one bookkeeper. Ask them to show their last manual cleanup, describe the next occurrence, and identify who could approve the pilot price.
2. Get two sanitized exports of the same layout plus one expected output. Confirm date order, sign convention, currency precision, and the QuickBooks account locale. Agree on pilot scope and the BHD 25 price before implementing a bespoke mapping.
3. Prototype the deterministic conversion locally. Preserve the input file. Block export on unresolved ambiguous dates, missing headers, or invalid amounts. Flag possible duplicate rows for review and preserve legitimate repeats. Compare accepted row counts and signed totals, then have the buyer check an import in an authorized test company.
4. Advance if the buyer pays, the test import matches expected rows and totals, and the buyer reuses the preset once. Target at least 50% less preparation time and log actual support minutes. Validate the same workflow with a second buyer before committing to store publication or recurring pricing.

Message template for the owner to send (drafted here, sent by them):

> Do you regularly fix a bank CSV before importing it into QuickBooks Online? I'd like to see the last one that needed work, with the transaction details removed. If you see that same format every month, I can set up a reusable conversion and walk through a test import with you for BHD 25.

## Resources Claw can use

- Use [Papa Parse](https://www.papaparse.com/docs) for local files and quoted or multiline fields. Use exact minor-unit arithmetic for the confirmed currency. Handle spreadsheet formula-like text defensively in text fields while keeping validated numeric amounts numeric. Add synthetic fixtures for BOM, quoted text, Arabic descriptions, ambiguous dates, signs, and repeated legitimate rows.
- Use [Chrome's unpacked extension tutorial](https://developer.chrome.com/docs/extensions/get-started/tutorial/hello-world), [Manifest V3](https://developer.chrome.com/docs/extensions/reference/manifest), [Side Panel](https://developer.chrome.com/docs/extensions/reference/api/sidePanel), and [extension storage](https://developer.chrome.com/docs/extensions/reference/api/storage) for non-sensitive mapping settings. Keep conversion logic independent of the extension UI so a local web demo can reuse it.
- Use [Playwright's extension-testing guide](https://playwright.dev/docs/chrome-extensions) with bundled Chromium and a disposable persistent profile. Run development and browser tests locally or in the project's existing test environment.
- Use [Chrome Web Store policies](https://developer.chrome.com/docs/webstore/program-policies/policies) for eventual listing, [YC's advice on getting the first customers](https://www.ycombinator.com/library/SF-how-to-get-your-first-10-customers) for validation, and [Rob Walling's one-small-product approach](https://robwalling.com/essays/2015/03/26/the-stair-step-method-of-bootstrapping) for product scope.
- The owner supplies buyer access, sanitized examples, expected output, maximum time budget, and authorization for any test environment, outreach, billing, or publication.

