# Redmine 7 migration: redmine_drawio

Start a Claude Code (or Codex) session on this repository, branch `redmine70-migration`, with:

> Read CLAUDE.md and docs/REDMINE7-MIGRATION.md, then carry out the Redmine 7 migration of this
> plugin as described there, on branch redmine70-migration. That includes the plugin's tests on
> PostgreSQL, every function exercised end to end on a real running Redmine in a
> browser (with and without permissions, failure paths included) with screenshots you looked at,
> and an OpenAI review of the diff when OPENAI_API_KEY is set. Report to me in Dutch at the end.

This file is the plan and the memory of that work. Update it as you go: verdicts, results,
what is left. Written 2026-10-06 from a measured analysis (report at the bottom).

## Status

| | |
|---|---|
| Plugin id | `redmine_drawio` |
| GEOxyz runs today | `master` |
| Upstream | mikitex70/redmine_drawio master @ ecf942ab2e6f48d82a438087a9a75e3a49083bc0 (2026-10-03); develop @ 6495a3a4d074b69d78bde6c4e07baaf63717200f |
| Runs on Redmine 7 as is | JA |
| Upstream sync | NIET NODIG: nothing: upstream master only adds the merge of GEOxyz's own PR #160; do NOT take develop 6495a3a (encrypts the API key server-side while drawioEditor.js:313 still base64/reverse-decodes it -> saving diagrams breaks) |
| Upstream sync 2026-10-14 | develop rewritten (now ecf942a + d5880ab + 0920e00 + 60fbbf1; 6495a3a is gone, d5880ab is its rewrite). **0920e00 (CWE-798 token) ported** in `3545e0f`; DMSF WebDAV part and 60fbbf1 (percentage sizes) available upstream, not taken. See "Upstream sync 2026-10-14" |
| After sync | n.v.t. |
| Complexity (1 trivial .. 5 rewrite) | 1 |
| Measured on | Redmine 7.0.1 (7.0-stable-GEOxyz + latest 7.0-stable), Rails 8.1.3.1, Ruby 3.3.6, PostgreSQL 16 and MariaDB 10.11 |
| Branch head when this file was written | `b1ca175` |
| Migration session (2026-10-06) | DONE, see "Result of the migration session" below. Branch tested on 7.0-stable-GEOxyz (PostgreSQL 16, MariaDB 10.11) and 5.1-stable (PostgreSQL 16) |
| Decisions of 2026-10-07 | DONE: all four decisions recorded under "Decided by Jan", q3 and q4 built (`3e51654`, `821dfa8`); tested on 7.0-stable-GEOxyz with PostgreSQL 16 only, alone and with 16 other GEOxyz plugins. Head `bd6ff1e` + this plan |

## Already on this branch

| commit | what |
|---|---|
| `eefb2bb` | Test for GEOxyz 29ddafa (macro dialog hook with a non-HTML request format). |
| `cdcbea1` | API key no longer in the page: the editor fetches it from `POST /drawio/api_key` (session + CSRF token, `Cache-Control: no-store`, only for users who may edit wiki pages or issues somewhere, 403 when the REST API is off) right before saving. Tests `test/integration/drawio_api_key_test.rb`, `view_hooks_test.rb`. |
| `9d4edaa` | `spec/spec_helper.rb`: the XSS system spec runs (it could not load before); second example with inline SVG, fails without the script filter. |
| `7aa9fb5` | Inline SVG: no more `!DOCTYPE svg PUBLIC ...` text above every diagram (regression from upstream 4b5fc8f, already on master). |
| `0cfed33` | Upload request URL-encodes the diagram name (names with `&`, `+`, `#` lost their image type). |
| `75bc422`, `a6ce52f`, `4bac31b`, `8bc06d9` | End-to-end scenarios for every function (`test/e2e/`, local diagrams.net stub in `test/e2e_support/`, plus one against the real embed.diagrams.net), screenshots for PostgreSQL (`docs/e2e/`), MariaDB (`docs/e2e/mariadb/`) and before pictures on 5.1 with master (`docs/e2e/before/`). |
| `c586635`, `0cfed33` | OpenAI review findings resolved (`docs/reviews/`). |
| `b29fd43` | Jan's decisions of 2026-10-07 (`docs/DECISIONS-2026-10-07.md`), written by the coordinating session. |
| `821dfa8`, `2dcbbe0` | Decision q4: the REST API warning names Administration -> Settings -> Integrations, built from core's labels in the user's language (10 locales, README). |
| `3e51654` | Decision q3: allowlist filter for inline SVG diagrams. |
| `bd6ff1e` | Screenshots of the full run after the decisions (PostgreSQL). |
| `3545e0f` | Upstream 0920e00 (CWE-798) ported: the editor saves with a signed 15-minute token (`RedmineDrawio::ApiToken`), never the API key; `POST /drawio/token` replaces `POST /drawio/api_key`. |
| (this commit) | Combined run 2026-10-14, finding 1: `DrawioMacrosTest` includes the route helpers, so every named route starting with `test` ran as a test (core `test_email_*`, which made the count move between 50 and 52; with all plugins `ldap_settings#test`, `test_connection`, `test_send` raised `UrlGenerationError`). The class now runs only its own methods; `test/unit/runnable_methods_test.rb` fails without the change. |

## Work list for the migration session

In this order: things that break, security, the GEOxyz changes, the open items, then the checks.

**Priority items**

1. Decide on the API key that is embedded (reversible) in every page; do not take upstream develop 6495a3a without the matching JS change.
   **DONE** (`cdcbea1`): key fetched on demand from `POST /drawio/api_key`; develop 6495a3a not taken. Choice recorded under "Open questions for Jan".

**Open items from the analysis** (Dutch; where they conflict with a decision or a priority item above, those win)

2. Current user's API key is embedded trivially reversible (base64+reverse) in every wiki/issue page (view_hooks.rb:121); upstream develop's fix breaks saving - needs a JS-side change too
   **DONE** with item 1. Before: `docs/e2e/before/wiki-png-edit-save.md` lists "page still embeds hashCode"; after: the scenario checks the page has no hashCode and exactly one POST to `/drawio/api_key` per save.
3. Add a plugin Gemfile (rspec-rails, capybara, selenium) if the XSS system spec should run in CI
   **DONE without a Gemfile** (`9d4edaa`): `.codex/test_setup.sh` already puts rspec-rails in `Gemfile.local`; capybara and selenium-webdriver are in Redmine's test group. A plugin Gemfile would ship test gems into production. Locally Chrome and chromedriver must match: here `SE_CHROMEDRIVER` (chromedriver 141) and `RMP_CHROME_BIN` (Playwright's Chromium 141); the GitHub runner has a matching pair.
4. Editor/save via diagrams.net not verified (external service)
   **DONE**: `test/e2e/real_diagrams_net.mjs` opens the real embed.diagrams.net from Redmine 7, adds an ellipse and saves (flow_1.png with the diagram source, `docs/e2e/real-diagrams-net-*.png`). All other save paths run against a local stub of the embed protocol so they do not depend on the service.

**Decided by Jan on 2026-10-07** (see "Decided by Jan")

8. q3: allowlist filter for SVG. **DONE** `3e51654`.
9. q4: warning text names the Redmine 7 tab. **DONE** `821dfa8`, `2dcbbe0`.
10. General: `alias_method` on a core method other plugins also patch. **Checked, nothing to change**:
    the plugin's only `alias_method`s (`helpers/textile_helper.rb`, `helpers/markdown_helper.rb`) are in
    the `Rails::VERSION::STRING < '5.0.0'` branch, never loaded on Redmine 7; on Redmine 7 every patch
    uses `prepend` (Textile/CommonMark helpers, RBPDF, UserPreference, String). Project > Settings,
    the issue list and an issue page checked with 16 other GEOxyz plugins: see "Together" below.

**Checks**

5. Run the plugin's whole test suite on Redmine 7.0-stable-GEOxyz with PostgreSQL (MariaDB and 5.1 dropped by Jan on 2026-10-07; the earlier runs stay as history).
   **DONE**, numbers under "Result of the migration session".
6. Check Redmine 7 webhooks against this plugin (see "Rules"), and note the result here even if nothing is needed.
   **Nothing needed**: the plugin adds no issue data and changes none; it only renders macros in the description/notes text, and the webhook payload (`issues/show.api.rsb`) carries that raw text, as the REST API always did. Saving a diagram goes through the REST API, so it triggers the normal issue-updated webhook like any API update.
7. Verify every feature of the plugin by hand on a running Redmine 7 (screenshots).
   **DONE**: inventory below, 14 plugin scenarios.

## GEOxyz changes to review or re-apply

These GEOxyz commits are on the branch GEOxyz runs today and therefore on this branch. Review each one against the code it now sits on (upstream merges and Redmine 7 core): drop it if upstream or core now does the same, rewrite it if it is not up to the quality rules below (tests, I18n, security, portability), keep it otherwise. Record the verdict per commit in this file.

| commit | date | subject | verdict |
|---|---|---|---|
| `29ddafa` | 2026-10-01 | fix: diff in Redmine repositories throws 404 | KEEP. Upstream merged it (PR #160), Redmine 7 core does not make it superfluous: a hook partial rendered with the controller's lookup formats still raises `MissingTemplate` (404) when those are not `:html`. Test added: `test/functional/macro_dialog_format_test.rb` fails without `formats: [:html]` (`Missing partial redmine_drawio/_macro_dialog with formats [:text]`), passes with it. The original repository-diff URL did not reproduce on 7.0 in an integration test (11 diff/entry/annotate URL forms, 3 Accept headers, all 200 with and without the fix), so the test pins the hook, not the URL. |

## After the upgrade (production)

Actions the person doing the upgrade must take, or know about, for this plugin:

- No migrations, no new settings, no data fixes.
- Run `bundle exec rake assets:precompile RAILS_ENV=production` after deploying the plugin (or restart
  with fresh file times). Redmine 7 (Propshaft) recompiles at boot only when an asset file is newer than
  `public/assets/.manifest.json`; a deploy that keeps file times (`rsync -a`, `cp -p`, tar) leaves the old
  `drawioEditor.js` in place, and then saving a diagram keeps using the old code. Seen in this session.
- The REST API must stay enabled (Administration > Settings > **Integrations** in Redmine 7, the tab
  was "API" before), as before: diagrams are saved through it.
- Inline SVG diagrams (only with "Enable SVG diagrams" on) now pass an allowlist: elements outside it,
  external CSS via `@import` (for example web fonts in a `<style>`) and unsafe links are dropped.
  Normal diagrams.net exports render unchanged (checked with the default diagram and saved diagrams);
  a diagram that loaded a web font falls back to the browser's font.
- Optional: until now every editable wiki/issue page carried the viewer's API key (reversible). If page
  sources may have been shared (saved HTML, support tickets, proxies that cache HTML), resetting API keys
  is the clean fix; nothing in this branch requires it.

## Result of the migration session (2026-10-06)

### Tests

| Redmine | database | minitest | rspec |
|---|---|---|---|
| 7.0-stable-GEOxyz (7.0.1, Rails 8.1.3.1, Ruby 3.3.6) | PostgreSQL 16.15 | 43 runs, 147 assertions, 0 failures, 0 errors, 2 skips | 2 examples, 0 failures |
| 7.0-stable-GEOxyz | MariaDB 10.11.14 | 43 runs, 147 assertions, 0 failures, 0 errors, 2 skips | 2 examples, 0 failures |
| 5.1-stable (Ruby 3.2.11) | PostgreSQL 16.15 | 43 runs, 141 assertions, 0 failures, 0 errors, 2 skips | 2 examples, 0 failures |
| 7.0-stable-GEOxyz + wiki_extensions, mermaid_macro, paste_as_wiki_tables (redmine70-migration) | PostgreSQL 16.15 | 41 runs, 147 assertions, 0 failures, 0 errors, 2 skips | 2 examples, 0 failures |
| **2026-10-07** 7.0-stable-GEOxyz, plugin alone | PostgreSQL 16.15 | 52 runs, 206 assertions, 0 failures, 0 errors, 2 skips | 2 examples, 0 failures |
| **2026-10-07** 7.0-stable-GEOxyz + 15 other GEOxyz plugins | PostgreSQL 16.15 | 52 runs, 206 assertions, 0 failures, 0 errors, 2 skips | 2 examples, 0 failures |
| **2026-10-14** 7.0-stable-GEOxyz, plugin alone | PostgreSQL 16.15 | 52 runs, 212 assertions, 0 failures, 0 errors, 2 skips (stable count: no route helpers any more) | 2 examples, 0 failures |
| **2026-10-14** + 15 other GEOxyz plugins + redmine_ldap_sync (has `ldap_settings#test`) | PostgreSQL 16.15 | 52 runs, 212 assertions, 0 failures, 0 errors, 2 skips; without the fix: `UrlGenerationError ... ldap_settings#test` | 2 examples, 0 failures |

Baseline before any change (7.0-stable-GEOxyz): 33 runs, 91 assertions, 0 failures, 2 skips on both
databases; rspec could not load (`cannot load such file -- spec_helper`). The 2 skips are the DMSF tests
(DMSF is not installed; GEOxyz does not run it). The run count moves by 2 between runs because Rails
counts two route helpers (`test_email_url/path`) as tests depending on load order, as noted in the analysis.
Boot and eager loading: the production server (eager load on) started on every run; the plugin has no migrations.

### End to end (production mode, `./.codex/e2e.sh`)

| run | scripts | screenshots | problems |
|---|---|---|---|
| 7.0-stable-GEOxyz, PostgreSQL (`docs/e2e/`) | 16 (smoke, core, 14 plugin scenarios) | 66 | 0 |
| 7.0-stable-GEOxyz, MariaDB (`docs/e2e/mariadb/`) | 16 | 66 | 0 |
| 7.0-stable-GEOxyz + 3 other GEOxyz plugins, PostgreSQL (not committed) | 15 (before `special_filename`) | 65 | 0 |
| before: 5.1-stable with master 29ddafa (`docs/e2e/before/`) | 3 | 15 | the 3 expected old behaviours (DOCTYPE text, hashCode in page, so no key request) |
| **2026-10-07**, 7.0-stable-GEOxyz, PostgreSQL, plugin alone (`docs/e2e/`) | 17 (smoke, core, 15 plugin scenarios) | 71 | 0 |
| **2026-10-07**, with 15 other GEOxyz plugins (not committed) | 17 | 70 | 2, both not drawio's (below); issue_edit_save stops at the reporter step for the same reason |
| before q3: `svg_sanitizer.mjs` with the old denylist (`docs/e2e/before/svg-sanitizer-*`) | 1 | 4 | 16: the iframe's script ran for admin, manager, reporter and outsider |

**Together, 2026-10-07** (`RMP_EXTRA_PLUGINS`, all on `redmine70-migration`): depending_custom_fields,
itil_priority, issue_templates, custom_workflows, view-customize, wiki_extensions, mermaid_macro,
paste_as_wiki_tables, issue_view_columns, subtask, tint_issues, view_issue_description,
description_macros, agile, checklists (issue_field_visibility removed, see below). Plugin tests:
52 runs, 206 assertions, 0 failures, 0 errors, 2 skips; rspec 2 examples, 0 failures. The issue list
and an issue page answer 200; all drawio scenarios pass. Findings, none caused by drawio (each
reproduced with redmine_drawio removed from the same checkout):
- Project > Settings: HTTP 500, `undefined method 'dcf_relevant_custom_fields'` (redmine_depending_custom_fields).
- `/issues/1` as reporter: 403, from redmine_view_issue_description (the Reporter role has no
  view_issue_description permission); expected for that plugin, but it hides diagrams in issues too.
- With redmine_issue_field_visibility added, `rake redmine:load_default_data` dies with
  `stack level too deep`: its `IssueQuery#initialize_available_filters` patch uses `alias_method`
  while redmine_agile uses `prepend` (the pattern of the general decision); for that plugin to fix.

Every screenshot was opened and looked at. Smoke found 0 plugin GET routes (the plugin adds only
`POST /drawio/api_key`); its settings page is in the smoke set.

### Inventory of functions

| function | how a user reaches it | scenario | screenshots |
|---|---|---|---|
| `{{drawio_attach(name[.png])}}` png diagram, default image when missing, stored attachment | wiki page / issue text | `macro_rendering.mjs`, `wiki_png_edit_save.mjs` | `macro-rendering-png-attachment`, `wiki-png-edit-save-default-image` |
| xml / drawio diagrams through the diagrams.net viewer (zoom, toolbar) | wiki page | `macro_rendering.mjs` | `macro-rendering-xml-drawio` |
| `size=` option | macro option | `macro_rendering.mjs` | `macro-rendering-options` |
| deprecated `{{drawio}}` macro (message) | macro | `macro_rendering.mjs` | `macro-rendering-options` |
| svg diagrams: refused with the setting off, inline with it on | macro + admin setting | `macro_rendering.mjs` | `macro-rendering-svg-disabled`, `-svg-enabled` (before: `before/macro-rendering-svg-enabled`) |
| inline SVG allowlist filter (q3): uploaded SVG with iframe, animate, obfuscated javascript: link; admin, manager, reporter, outsider | macro + svg setting on | `svg_sanitizer.mjs`, unit `adapt_svg_test.rb` | `svg-sanitizer-admin/manager/reporter/outsider` (before: `before/svg-sanitizer-*`) |
| edit + save png on a wiki page (new attachment `_1`, macro rewritten, new version) | double click | `wiki_png_edit_save.mjs` | `wiki-png-edit-save-*` (6) |
| edit + save svg (inline) and xml (viewer toolbar Edit) | double click / toolbar | `svg_xml_edit_save.mjs` | `svg-xml-edit-save-*` (3) |
| edit + save in an issue description and in a note | double click | `issue_edit_save.mjs` | `issue-edit-save-*` (4) |
| names that need URL encoding | double click | `special_filename.mjs` | `special-filename-saved` |
| real diagrams.net editor | double click, default service URL | `real_diagrams_net.mjs` | `real-diagrams-net-*` (3) |
| empty diagram refused, exit without saving | editor | `editor_cancel_empty.mjs` | `editor-cancel-empty-*` (2) |
| who may edit: manager yes; reporter (wiki) and outsider read only; private project 403; anonymous read only; token endpoint 200 / 422 without CSRF / 403 anonymous | page | `permissions.mjs` | `permissions-*` (5) |
| save authentication: every REST request of a save carries `X-Redmine-Drawio-Token`, none an API key; saving as admin and as member | double click | `wiki_png_edit_save.mjs`, `special_filename.mjs` (admin), `drawio_token_test.rb`, `api_token_test.rb` | `wiki-png-edit-save-saved-in-place`, `special-filename-saved` |
| reporter on issues: editable through add_issue_notes (`Issue#editable?`) | issue | `issue_edit_save.mjs` | `issue-edit-save-reporter` |
| jsToolBar button + macro dialog (insert, edit in place, svg only when enabled), wiki and new issue form | editor toolbar | `toolbar_macro_dialog.mjs` | `toolbar-macro-dialog-*` (6) |
| plugin settings (service URL, svg switch, empty URL falls back to default, non-admin 403) | Administration > Plugins > Configure | `plugin_settings.mjs` | `plugin-settings-*` (4) |
| "Drawio UI" preference passed to the editor as `ui=` | My account | `my_account_ui.mjs` | `my-account-ui-*` (2) |
| REST API off: admin warning on every page naming Administration -> Settings -> Integrations (q4), none for reporter and outsider, saving fails with an alert and stores nothing | Administration > Settings > Integrations | `rest_api_disabled.mjs`, `view_hooks_test.rb` | `rest-api-disabled-*` (4) |
| PDF export of wiki page and issue (RBPDF patch for stored diagrams) | Also available in: PDF | `pdf_export.mjs` | `pdf-export-*` (3) |
| diagrams in notification mails | issue note | `mail_notification.mjs` | `mail-notification-mail` |
| hook: macro dialog for a non-HTML request format (GEOxyz 29ddafa) | every page | minitest `macro_dialog_format_test.rb` | - |
| `{{drawio_dmsf}}` macro and DMSF saving | DMSF module | not tested: DMSF not installed at GEOxyz (2 skipped tests) | - |
| CKEditor / TinyMCE toolbar adapters | other text formatting | not tested: GEOxyz uses CommonMark with jsToolBar | - |
| Easy Redmine branch | Easy Redmine | not applicable | - |

### Reviews

- Own review of the whole diff: no open finding. Checked in particular: `POST /drawio/api_key` is
  reachable only with the session and the CSRF token (an API key or `?format=json` makes the request an
  API request, where the session is ignored and the user is anonymous, so 403), the before_action stops on
  `head`, no SQL, no user input in HTML, no new user-visible strings (the failure shows the HTTP status
  text as before).
- OpenAI review (gpt-5), three rounds, every finding answered in `docs/reviews/`:
  `openai-2026-10-06-a6ce52f.md` (2 findings, fixed in `c586635`), `openai-2026-10-06-c586635.md`
  (3 findings: 1 fixed in `0cfed33`, 2 rejected with evidence), `openai-2026-10-06-0cfed33.md`: no findings.
- 2026-10-07, commits after the decisions (`b29fd43..bd6ff1e`): own review (allowlist checked against
  namespaced tags, `xlink:href` with and without a bound prefix, entity- and tab-obfuscated schemes,
  elements nested in removed ones, the img-data-URI path of the svg-off setting; the warning path is
  built from core labels, no user input) and OpenAI `openai-2026-10-07-bd6ff1e.md`: no findings.

### Found and not changed (pre-existing, also on master and/or Redmine 5.1)

- An unsupported extension (`{{drawio_attach(notes.txt)}}`) gives a macro error with the server path of
  the plugin (`No such file or directory @ rb_sysopen - .../spec/defaultImage.txt`): the extension check
  `/.*(\.(png|svg|xml|drawio))?$/` matches everything. Seen in `docs/e2e/macro-rendering-options.png`.
- `{{drawio_attach}}` without a name would raise in `strip_non_filename_chars(nil)` instead of showing
  "Please set a diagram name" (code reading, not run).
- PDF export of a diagram that has no attachment yet shows the tail of a base64 string instead of an
  image (RBPDF does not take the data: URI); same on 5.1 with master (`docs/e2e/before/pdf-export-wiki-default.png`).
  Stored diagrams are fine.
- Notification mails carry the editor attributes (`data-drawio-*`, title "Double click to edit diagram") for
  recipients who may edit; inert in a mail client.
- `RedmineDrawio::Macros.js_safe` always returns `''` (the `if` result is discarded), so `pageName` is
  always empty; saving works anyway (code reading).
- After a failed save (REST API off) the new image stays in the page until reload; nothing is stored.
- The inline default SVG has no width (viewBox only) and fills the column; upstream's scaling choice (#151).

Combined run of 2026-10-14 (coordinator, 44 plugins), findings 2 and 3:
- rspec `2 examples, 2 failures` with `Selenium::WebDriver::Error::SessionNotCreatedError`: the harness
  has no Chrome. Environment, not code: the system spec needs Chrome plus a chromedriver of the same
  major version (here `SE_CHROMEDRIVER` and `RMP_CHROME_BIN`, see work list item 3); with them it is
  `2 examples, 0 failures` in the same checkout. Without them it fails rather than skips, by design.
- H6 (shared `.codex` kit): `start_server.sh` writes `email_delivery` under `default:` in
  `config/configuration.yml`, which Redmine also applies to the test environment; it should be written
  for `$RMP_SERVER_ENV`. Recorded here, not changed in this repo's copy: the kit is shared and fixed
  centrally. This plugin's tests do not depend on it (mail is only read in the e2e run).

Combined run of 2026-10-14, finding 4 (reported by the coordinator from redmine_ai_triage's tests):
the admin REST API warning was written into `flash[:warning]` while the layout rendered (hook
`view_layouts_base_body_top`), which replaced a warning the controller had set for the same request
and kept drawio's text in the flash for the next request. Fixed: the hook renders its own
`div.flash.warning#flash_drawio_api_warning` (core's warning icon) and moves it to the top of
`#content`, where Redmine renders its flash; the page looks the same
(`docs/e2e/rest-api-disabled-admin-warning.png`). `test/functional/api_warning_flash_test.rb` fails
without it (controller warning lost, flash not empty). Tests 2026-10-14 after the fix: 55 runs,
224 assertions, 0 failures, 0 errors, 2 skips, rspec 2 examples, 0 failures, alone and with 16 other
GEOxyz plugins (incl. redmine_ldap_sync).

Kit notes (not in this plugin): `.codex/test_setup.sh` runs `$SUDO -u postgres` with an empty `$SUDO`
when root (role created by hand here); `start_server.sh` keeps a pipe open when its output is piped
(`| tail`), so pipe it to a file; with `mise` on the PATH, `common.sh` picks Ruby 3.4 for Redmine 7
(set `MISE_BIN` to a missing path to use the system Ruby).

### Upstream sync 2026-10-14

Upstream (mikitex70/redmine_drawio) rewrote `develop`: it is now `ecf942a` (= our base) + `d5880ab`
(the former 6495a3a, server-side encryption of the API key) + `0920e00` "fixed CWE-798 (fixes #161)"
+ `60fbbf1` "diagram sizes now accepts percentage (#164)". Latest release is still v1.5.5. The warnings
about 6495a3a elsewhere in this file are history.

- **0920e00, ported** (`3545e0f`), approved by Jan on 2026-10-14 (bring plugins up to date with upstream
  overnight). Reviewed: a signed token (`ActiveSupport::MessageVerifier`, secret derived from
  `secret_key_base`) carrying only `redmine_drawio:<user id>`, 15 minutes, refused for locked users and
  pending 2FA; `ApplicationController#find_current_user` (prepend, no other GEOxyz plugin patches it)
  accepts it only on API requests where the API key would be accepted, with the REST API on, so it grants
  exactly the user's API rights. Taken verbatim: `lib/redmine_drawio/api_token.rb`,
  `patches/application_controller_patch.rb`, `test/unit/lib/redmine_drawio/api_token_test.rb`. Kept from
  our side: upstream embeds the token in the page (`hashCode`), so a page open longer than 15 minutes can
  no longer save (the drawing is lost when the upload fails); our editor instead fetches a fresh token from
  `POST /drawio/token` right before saving (session + CSRF, no-store, edit permission somewhere, 403 with
  the REST API off). Remaining divergence from upstream: that endpoint and the JS that calls it.
- **Available upstream, not taken**: the DMSF WebDAV token patch of 0920e00
  (`patches/dmsf_webdav_controller_patch.rb` and its tests; DMSF is not installed at GEOxyz), `AGENTS.md`
  (conflicts with ours), and 60fbbf1 (percentage diagram sizes in macro, dialog and 9 JS locales; a
  feature, not isolated). Take them with the next upstream release if wanted.
- OpenAI review of the port (`docs/reviews/openai-2026-10-14-a9b9cc9.md`): 1 finding, fixed: no token
  (403) while two-factor activation is pending. After it: 75 runs, 309 assertions, 0 failures, 0 errors,
  2 skips; rspec 2 examples, 0 failures; alone and with 16 other GEOxyz plugins (7.0-stable-GEOxyz 8dae014, Rails 8.1.4).
- Tests 2026-10-14 after the port: 74 runs, 302 assertions, 0 failures, 0 errors, 2 skips; rspec 2
  examples, 0 failures; identical alone and with 16 other GEOxyz plugins. e2e: 17 scripts, 69 screenshots,
  0 problems (`real_diagrams_net.mjs` took its offline path: the egress proxy answers 403 to the browser
  for embed.diagrams.net in this container today; the 2026-10-06 screenshots of the real editor remain).
- Found while testing, not drawio's: **redmine-view-customize puts the current user's API key in every
  page** (`ViewCustomize.context.user.apiKey`, once the user has a key). With that plugin installed the key
  is in the page again, whatever drawio does. For that plugin's plan.

### Upstream sync 2026-12-15 (master 1.5.10 merged into this branch)

Jan decided on 2026-12-15 to merge `master` (upstream 1.5.5 -> 1.5.10, 15 commits) into `redmine70-migration`.
Taken: d5880ab and 0920e00 (CWE-798 token), 2451e9b (rbpdf patch only on Redmine < 5, so core's image type
check is not bypassed), #162 (fieldset in issues), no self-closing of empty elements in inlined SVG, the
redmine_wysiwyg_editor toolbar fixes, 60fbbf1 (diagram size in px or %, locale key in all 10 locales),
the DMSF WebDAV token patch (with its tests; DMSF is not installed, so they skip), version 1.5.10.
Conflicts and how they were resolved:

- `AGENTS.md` (add/add): ours kept (points to CLAUDE.md); upstream's describes a repo without CI or lint.
- `lib/redmine_drawio/hooks/view_hooks.rb`: upstream's `hash_code` (token in the page) not taken, the
  editor fetches a fresh token from `POST /drawio/token` (see the 2026-10-14 sync).
- `assets/javascripts/drawioEditor.js`: ours kept (token fetched before saving); upstream's `authHeaders()`
  and #162 fieldset fix merged cleanly around it.
- `lib/redmine_drawio.rb`: both requires; the DMSF patch loads like the other patches (`require File.expand_path`,
  already how this branch loads its patches on 7.0) and `patch_dmsf_webdav` also runs in `to_prepare`.
- `lib/redmine_drawio/macros.rb` `adaptSvg`: `normalize_dimension` (px/%) from upstream, the DOCTYPE drop and the
  allowlist `sanitizeSvg` from this branch, then upstream's "keep empty elements open" step (after the allowlist).
- `test/unit/lib/redmine_drawio/adapt_svg_test.rb`: both sets of tests; upstream's iframe self-closing test used an
  `<iframe>` inside `<body>`, which the allowlist removes, so it now uses an empty `<div>` and a second test pins
  that an iframe is removed without swallowing the markup after it.
- `test/integration/api_token_test.rb` and `dmsf_webdav_test.rb` (re-added by master) read the token from the page
  (`hashCode`); they now fetch it with `POST /drawio/token`, the way the editor does.
- `config/locales`: upstream added `drawio_dlg_dimension_hint` to en and it only; added to the other 8 locales.

Tests 2026-12-15, 7.0-stable-GEOxyz, PostgreSQL 16.15, Ruby 3.3.6: 96 runs, 419 assertions, 0 failures,
0 errors, 10 skips (DMSF not installed); rspec 2 examples, 0 failures; e2e 17 scripts, 0 problems.

### Decided by Jan (2026-10-07)

Source: `docs/DECISIONS-2026-10-07.md` (`b29fd43`), answers given in the coordinating session.
Jan's notes are quoted verbatim.

1. **q1, API key**: Jan chose A, "Ophalen bij het opslaan (zo laten)": "De sleutel staat niet meer in
   de pagina en er is geen herbouw nodig; optie B kan later nog altijd." Already built (`cdcbea1`);
   kept, nothing else to do. Saving without the REST API (option d of the question) stays possible later.
2. **q2, offering the fixes and reporting develop 6495a3a upstream**: Jan chose B, "Niet aanbieden,
   alleen bij GEOxyz": "Geen extern contact; de fixes blijven alleen in de GEOxyz-versie." No code;
   nothing is offered or reported to mikitex70. The fixes stay on this branch only.
3. **q3, SVG security**: Jan chose B, "Strengere filter bouwen (aparte wijziging)": "Een filter die
   alleen toegelaten SVG-onderdelen doorlaat, nodig als je SVG-diagrammen wilt aanzetten." Built in
   `3e51654`: `RedmineDrawio::Macros.sanitizeSvg` keeps only known elements (SVG shapes, text, gradients,
   filters, the XHTML that diagrams.net uses in foreignObject), removes everything else with its
   content (script, iframe, object, embed, animate, set, ...), drops on* attributes, keeps URL attributes
   only for fragments, http(s), mailto, relative URLs and data: images (scheme checked after removing
   whitespace and control characters), and drops styles with javascript:, expression(), behavior,
   -moz-binding or @import. Tests: 5 unit cases that fail with the old filter, 2 that pin what must stay;
   browser `test/e2e/svg_sanitizer.mjs` as admin, manager, reporter and outsider (old filter: the
   iframe's script ran for all four).
4. **q4, warning text**: Jan chose A, "Aanpassen als kleine opvolging": "De tekst klopt weer met
   Redmine 7; omdat GEOxyz niet op 5.1 blijft, hoeft de oude naam niet bewaard te worden." Built in
   `821dfa8`: the warning takes the path from core's labels (`label_administration`, `label_settings`,
   `label_integrations`), so it reads "Administration -> Settings -> Integrations" in English and follows
   the admin's language; 2 tests fail without it; e2e `rest_api_disabled.mjs` checks the text and that
   reporter and outsider see no warning.

General decisions of the same day, applied to this plan: no Redmine 5.1 compatibility (rule replaced
below; the 5.1 results above are history), PostgreSQL only (MariaDB results above are history, no
longer required), deface not used by this plugin, `alias_method` checked (work list item 10),
GitHub Actions stay manual only.

## How to test

```sh
./.codex/redmine_clone.sh 7.0-stable-GEOxyz      # or 5.1-stable / 6.1-stable / 7.0-stable
./.codex/test_setup.sh                                 # RMP_DB=mariadb for MariaDB, RMP_PROVISION_DB=0 if a server runs
./.codex/test_plugin.sh                                # minitest + rspec of this plugin
```

```sh
./.codex/start_server.sh       # real Redmine (production mode) with this plugin, seeded users and projects
./.codex/e2e.sh                # browser: smoke over the plugin's pages, core issue flows, test/e2e/*.mjs
./.codex/openai_review.sh      # independent OpenAI review of the diff, only when OPENAI_API_KEY is set
```
Write one scenario per function in `test/e2e/<function>.mjs` (example at the top of
`.codex/e2e/lib.mjs`); screenshots and a table per scenario land in `docs/e2e/`. Users:
`admin`, `manager` (every permission), `reporter` (no plugin permissions), `outsider` (no
membership); password `Redmine7Test!`. Needs Node with Playwright and Chromium
(`npm install -g playwright && npx playwright install --with-deps chromium`).

On GitHub the same runs by hand only: Actions > "Redmine tests (manual)" > Run workflow (tick
"e2e" for the browser run; screenshots come back as an artifact).

The coordinator's harness (`plugin-check.sh` in the migration kit, kept outside this repo) adds a
browser smoke test of every page the plugin adds and runs all GEOxyz plugins together; the
results quoted in the analysis come from it.

## How the migration session works (same for every plugin)

1. **Start**: `git fetch && git checkout redmine70-migration && git pull`. Read this whole file,
   including the analysis report at the bottom. Do not reopen decisions recorded here.
2. **Baseline, before you change anything**:
   - the plugin's tests on Redmine 7.0-stable-GEOxyz with PostgreSQL;
   - a real running Redmine with this plugin (`./.codex/start_server.sh`) and the browser run
     (`./.codex/e2e.sh`: smoke over every page the plugin adds, plus the core issue flows).
   Write the numbers here. Something already broken now is a finding, not your regression.
3. **Inventory of functions**: list every function of the plugin in this file, in a table
   "function | how a user reaches it | scenario | screenshot". Take them from the README,
   `init.rb` (permissions, menus, settings, project modules), routes, hooks and view
   overrides, macros, mail handling, API endpoints, rake tasks and cron jobs. This table is the
   coverage list for step 8; a function that is not in it will not be tested.
4. **GEOxyz changes**: go through the table above, one item at a time. Each kept or re-made change
   is its own commit with a test that proves it. Record the verdict in the table.
5. **Work list**: then the numbered list, in order. One concern per commit.
6. **Portability**: tests and e2e run on PostgreSQL 16 (Jan, 2026-10-07); keep SQL portable where
   that costs nothing. Migrations must be reversible and are run down and up on PostgreSQL.
7. **Together**: run with the other GEOxyz plugins installed (the migration kit's harness, or
   `RMP_EXTRA_PLUGINS`). A failure that only appears in combination is a finding to record here.
8. **End to end, visually, every function**: on the real Redmine from `start_server.sh`
   (production mode, the way GEOxyz runs it), write one scenario per function in
   `test/e2e/<function>.mjs` with `.codex/e2e/lib.mjs` and run them with `./.codex/e2e.sh`.
   - Each function as the users that matter: `admin`, `manager` (every permission, the
     plugin's included), `reporter` (member without the plugin's permissions), `outsider`
     (no membership, private project must stay invisible).
   - The failure paths too: setting off, permission absent, empty state, invalid input, the
     value that used to raise. A refusal that is shown is evidence as much as a success.
   - One screenshot per function and per path, with a caption saying what it proves. Open
     every screenshot and look at it: a picture nobody looked at proves nothing. Commit them
     in `docs/e2e/` and list them in the inventory table.
   - Functions without a page (mail in and out, REST API, rake tasks, cron, webhooks): exercise
     them against the same running instance (mails land in `redmine/tmp/mails`, `t.mails()`
     reads them; API through `t.page.request`) and record command and result.
   - Before pictures where behaviour or layout changes: the code before the change, on Redmine 7,
     same scenarios, `RMP_E2E_OUT=docs/e2e/before`.
9. **Independent review**: first your own, adversarial: re-read the whole diff as if someone
   else wrote it and you are paid to reject it. Then, **when `OPENAI_API_KEY` is set in the
   session**, `./.codex/openai_review.sh`: it sends the diff of this branch to an OpenAI model
   and writes `docs/reviews/openai-<date>-<sha>.md`. Every finding gets a `Resolution:` line
   there (fixed in <commit>, with a test, or why not). Fix, re-run the tests and the e2e set,
   and run the review again until it has nothing new that you accept. Without the key: write
   "OpenAI review: skipped, no OPENAI_API_KEY" in the report; never send code anywhere else.
10. **After the upgrade**: anything the production upgrade must do for this plugin (data fixes,
    settings, cron, files, removed features) goes into the section "After the upgrade".
11. **Finish**: update "Status", the inventory and the work list in this file, push
    `redmine70-migration`, and report: what changed, test numbers on both databases, e2e
    numbers (scenarios, screenshots, problems), the review result, what is left, what needs Jan.

### Stop and ask Jan when
- a GEOxyz change would be lost or behave differently for users;
- a new gem, a new setting with user impact, or a schema change not required by Redmine 7 seems needed;
- the change would send data to an external service (the OpenAI review of the code diff is the
  one exception Jan approved, and only when the key is present);
- upstream and GEOxyz disagree on behaviour and both are defensible.

## Rules

- **Target**: Redmine 7.0-stable-GEOxyz (https://github.com/jcatrysse/redmine), Rails 8.1, Ruby 3.3+.
  Core sources for comparison: branches `5.1-stable`, `6.1-stable`, `7.0-stable`, `7.0-stable-GEOxyz`.
- **Evidence**: never report a test, lint, browser check or review as passed without having seen
  it. Quote the summary lines; list the screenshots. "Should work" is not a result, and a green
  test suite is not proof that a feature works in the browser.
- **Tests**: never skip, delete or weaken a test. A test that encodes Redmine 5 markup or
  behaviour is updated to Redmine 7, with the reason in the commit. Every fix gets a test that
  fails without it.
- **Minimal diffs** in the plugin's own style. No reformatting, no unrelated refactoring.
  Something wrong elsewhere: write it down here, do not fix it in passing.
- **Security**: authorization on every action and entry point; `safe_attributes`, never
  `to_unsafe_hash` into `update`; no SQL built from params; no secrets in logs; no `html_safe` on
  user input.
- **Webhooks (new in Redmine 7)**: core sends issue payloads (core `issues/show.api.rsb`, rendered
  as the webhook owner) to webhook endpoints, past plugin hooks and controller patches. If the
  plugin hides, adds or changes issue data, make webhooks consistent with that or record why not.
- **Redmine 7 conventions**: SVG icons through `sprite_icon` (the `icon icon-*` CSS is gone),
  Propshaft assets under `assets/` (`/assets/plugin_assets/<id>/...`), the new header and user menu,
  `ContextMenus::*Controller`, Loofah-based text formatting, Chart.js as an ES module, sudo mode
  (on by default: `t.sudo()` in a scenario). The breaker list is in the migration kit's CHECKLIST.md.
- **Locales**: keep the locales the plugin ships in sync; translate a new key by matching the
  closest existing key in the same file, not from scratch; do not add new languages.
- **Target only Redmine 7** (Jan, 2026-10-07): GEOxyz goes straight to Redmine 7, no backports to 5.1,
  nothing cherry-picked to the default branch or the branch production runs today; `redmine70-migration`
  is what goes live. Do not add code paths that exist only for 5.1.
- **PostgreSQL only** (Jan, 2026-10-07): production runs PostgreSQL 16; tests and e2e on PostgreSQL.
  Keep SQL portable where that costs nothing; a MariaDB-only problem is a note, not a blocker.
- **Patching core**: a core method that other installed plugins also patch is patched with `prepend`,
  never `alias_method` (Jan, 2026-10-07).
- **Git**: work on `redmine70-migration` only; never push to the default branch; never force-push
  a branch someone else uses. Descriptive commit messages (what and why). Push after every
  commit, together with the updated status in this file: a cloud session can stop at a usage
  limit, and work that is not pushed is lost with its container.
- **GitHub Actions**: manual only (`workflow_dispatch`). Do not add push, pull_request or schedule
  triggers.

## Definition of done

- All items of the work list are done or explicitly deferred with a reason, in this file.
- The plugin's tests are green on Redmine 7.0-stable-GEOxyz with PostgreSQL
  (numbers in this file); boot, production-like eager load, migrations up/down OK.
- Every function in the inventory exercised end to end on a real running Redmine, with and
  without permissions and on its failure paths; `./.codex/e2e.sh` green; screenshots looked at,
  committed in `docs/e2e/` and listed.
- Review done: your own, and the OpenAI review when the key is present, every finding resolved
  in `docs/reviews/`.
- No new failure when run together with the other GEOxyz plugins.
- "After the upgrade" lists every action production needs; "Status" is current.


## Analysis report (2026-10-06, Dutch)

# redmine_drawio
- Gebruikte branch: master @ 29ddafa (2026-10-01) - plugin id redmine_drawio, versie 1.5.5
- Upstream: mikitex70/redmine_drawio - upstream HEAD master @ ecf942a (2026-10-03); develop @ 6495a3a (2026-10-03)
- Fork t.o.v. upstream: 0 eigen commits die upstream niet heeft (29ddafa is via PR #160 upstream gemerged), 1 upstream-commit ontbreekt: de merge-commit ecf942a zelf, zonder inhoudsverschil (`git diff 29ddafa ecf942a` leeg).
- Andere relevante branches: upstream `develop` (= master + 6495a3a "remove hardcoded secret in view_hooks.rb", 6d73ab8/dae53c2 zijn dezelfde patches als op master).

## 1. Werkt out of the box op Redmine 7?   JA
- Harness (`results/1006-085043-s1-redmine_drawio_origin_master`): boot OK, eager OK, migraties OK, minitest 33 runs / 91 assertions / 0 failures / 0 errors / 2 skips, smoke 60/60. Bij de herhaalde run is het 31 runs, 91 assertions: 2 helpermethodes `test_email_url/test_email_path` worden afhankelijk van de seed als test meegeteld. Geen echt verschil.
- rspec: `spec/system/cross_site_scripting_spec.rb` (1 system spec, Capybara + browser). De plugin heeft geen Gemfile en declareert dus geen rspec. De gecorrigeerde harness meldt `FAIL rspec: no summary (rc=1)`, maar de log zegt `can't find executable rspec for gem rspec-core ... not currently included in the bundle` = geen rspec in de bundle (geen testfout). Het WARN-patroon van de harness herkent deze Bundler-4-melding niet.
- Macro-rendering op R7 (browser, wiki + issue, CommonMark): `{{drawio_attach(myDiagram)}}` -> `<img class="drawioDiagram" src="data:image/png;base64,...">` (standaarddiagram geladen, dubbelklik -> `editDiagram(...)`). `{{drawio_attach(other.svg, size=200)}}` -> inline SVG. `{{drawio_attach(x.xml)}}` -> `.mxgraph`-div. In de issue-description hetzelfde. jsToolBar-knop `jstb_drawio_attach` aanwezig in de wiki- en issue-editor, icoon via `/assets/plugin_assets/redmine_drawio/...` (Propshaft OK). `Drawio`-global aanwezig. Macro-output komt na de Loofah-sanitizer, dus wordt niet gestript. De plugin saneert SVG zelf (upstream 4b5fc8f, aanwezig).
- Niet geverifieerd: de editor zelf (embed.diagrams.net is extern) en opslaan via de REST API.

## 2. Upstream sync?   NIET NODIG
- Upstream master heeft niets nieuws (alleen de merge van GEOxyz' eigen PR).
- Upstream `develop` 6495a3a **niet** overnemen: die versleutelt de API-key server-side (`MessageEncryptor`), terwijl `assets/javascripts/drawioEditor.js:313` (`getHash()`) die nog als base64-omgekeerde string decodeert voor de `X-Redmine-API-Key`-header (`drawioEditor.js:420,559,574,587`). Opslaan van diagrammen breekt dan. De onderliggende zorg is terecht: de API-key van de ingelogde gebruiker staat triviaal omkeerbaar in elke wiki- en issuepagina (`lib/redmine_drawio/hooks/view_hooks.rb:121`).

## 3. Werkt na sync op Redmine 7?   n.v.t.

## 4. Complexiteit en blokkers   score 1
- Blokkers: geen.
- Stille breuken: geen gevonden. `Redmine::WikiFormatting::Markdown` en `alias_method_chain` staan achter versiechecks (`helpers/markdown_helper.rb:6,29`). Hardcoded `plugin_assets/redmine_drawio/...`-paden staan alleen in de TinyMCE/CKEditor-takken (`drawio_jstoolbar.js:172`, `drawioEditor.js:744`); GEOxyz gebruikt jsToolBar (niet geverifieerd voor CKEditor/TinyMCE).
- Beveiliging (bestaand, niet R7): API-key in de pagina (zie 2).
- Overlap met Redmine 7 core: geen (core heeft geen diagrameditor; SVG-preview #44126 gaat over bijlagen, niet over macro's).
- Open werk voor ansif:
  1. Beslissen over de API-key-blootstelling: niet develop 6495a3a overnemen zonder bijbehorende JS-wijziging. Upstream melden dat develop het opslaan breekt.
  2. Eventueel een plugin-Gemfile met rspec-rails/capybara/selenium als de XSS system spec in CI moet draaien.

## Branch redmine70-migration
- Basis: origin/master @ 29ddafa (geen wijzigingen nodig)
- Commits: geen (branch = origin/master)
- Eindresultaat harness (`results/1006-093003-s1-redmine_drawio_redmine70-migration`, gecorrigeerde harness): boot OK, eager OK, migraties OK, minitest 31 runs / 91 assertions / 0 failures / 0 errors / 2 skips, rspec niet uitvoerbaar (geen rspec-gem; harness toont FAIL "no summary"), smoke 60/60
- Rollback migraties: n.v.t. (geen migraties)

