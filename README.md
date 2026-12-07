# NZ Charities Map

An interactive map of every registered charity and group in Aotearoa New Zealand that has a street address,
built from the Charities Services register and kept up to date nightly. Visitors can search by name
or registration number (CC12345), filter by sector, and open any charity's register profile.
Admins get a triage screen for the addresses the geocoder couldn't place with confidence.

Everything runs on free tiers: Supabase (Postgres + PostGIS + Auth + Storage), GitHub Actions,
Netlify, OpenFreeMap and LINZ.

```
Charities Services OData ──► GitHub Actions, nightly ──────────────► Supabase Postgres + PostGIS
 (the public register)       scripts/sync_charities.py                  │ RLS, RPCs, Auth, Storage
                             clean address → LINZ → Photon              │
                             SUCCESS / NEEDS_REVIEW                     ├──► public map  (/)
                                                                        │    Vite + React 19 + MapLibre 6 on Netlify
                                                                        └──► admin triage (/admin/triage)
                                                                             Supabase Auth + Netlify Function geocoder
```

## Pages for search engines

The map runs in JavaScript, so search engines and AI crawlers can't read it on their own. After
`vite build`, `npm run build` runs `scripts/seo/build-pages.mts`, which reads the same public data
as the map and writes plain HTML pages into `dist/`:

* `/charity/cc12345/`: one page per charity, with its purpose, address, phone, email, website, social pages (Facebook, Instagram, X …, cleaned up by the sync from the register's free-text fields) and nearby charities. Every address is lower case, because Netlify redirects addresses with capitals to lower case.
* `/region/wellington/` and `/region/wellington/lower-hutt-city/`: Stats NZ's 16 regions (plus the Chatham Islands) and their districts and cities, with Auckland split into its 21 local board areas. Each charity is placed by its pin, using the official boundaries saved in `scripts/seo/areas.json` (© Stats NZ, CC BY 4.0). Stats NZ updates them each year: run `npm run seo:areas` and commit the new file.
* `/in/nelson/`: one page per town with 3 or more charities, listing all of them by sector. "Wellington CBD", "Auckland Central" and the like count as the town itself (see `townKey` in `scripts/seo/model.mts`). Towns with more than 400 also get one page per sector (`/in/auckland/health/`)
* `/sector/health/` and `/browse/`: the index pages (the map's header links to `/browse/`)
* `/sitemap.xml`, plus a `Sitemap:` line added to `robots.txt`

The pages are rebuilt on every deploy. To refresh them weekly between code changes, create a
build hook in Netlify and save its URL as the `NETLIFY_BUILD_HOOK` repository secret; the
Saturday full sync then triggers a deploy. Builds without Supabase settings skip this step, and
`SEO_PAGES=off` turns it off. If the data can't be loaded, the build fails, so Netlify keeps
the current site live. Tests: `npm run test:pages`.

## Annual return checks (admins only)

`scripts/return_checks.py` reads the Charities Register's public data feed each week (the
"Annual return checks" workflow) and lists, at `/admin/returns`, charities whose annual returns
are worth a closer look. These are the ten checks that need nothing but the feed (checks that
read the financial statement PDFs come later):

* **Acceptance.** A1: the latest return's year end isn't the registered balance date. A2: the
  tier doesn't suit the charity's size: over its limit for longer than the
  [rules](https://www.charities.govt.nz/annual-reporting/which-tier-will-i-use) allow, or moved
  down to a tier it's too big for, judged by each year's own limits.
* **Register.** B1: the next return is overdue (the page lists those more than 60 days late; the
  feed has no extensions). B2: a year is missing between two returns. B3: a Tier 4 return's
  "last year" figures differ from last year's own return.
* **Indicators.** I1: liabilities exceed assets. I2: three deficits in a row. I3: income or
  spending tripled or fell to a third. I4: staff pay but no staff. I5: the same income and
  spending as the year before.

Every result is public data read after publication: returns being processed, withheld returns
and group filings the feed doesn't record are invisible, so some findings are wrong.

The results never reach the public site: an automated check can be wrong. Setup: run
`supabase/migrations/20261027010000_return_checks.sql`, then the workflow once. Try it without
the database: `uv run scripts/return_checks.py --dry-run findings.json`.

## Intelligence (admins only)

`scripts/intelligence.py` reads every registered charity's last five years from the same public
data feed each week (the "Intelligence" workflow): its annual returns, its officers and what it
says it does. Three pages at `/admin/intelligence` show the result:

* **Sector overview.** The charities with the most signals, how many each signal picks out,
  revenue and expenses year by year, annual returns filed on time, who charities serve and
  where. The sector and reporting tier filters apply to all of it.
* **Watchlist.** Every charity ranked by one measure, or by how many signals it has. Sort by any
  column, filter by reporting tier and sector, search, and download the list as a CSV file. The
  address keeps the view, so a list can be shared.
* **Charity profile.** One charity: 5 years of figures, when each annual return was due and
  filed, its officers year by year, and every measure compared with the charities in its
  reporting tier, with a sentence saying why it has a signal. It also lists what the annual
  return checks found.

The pages are built from Fluent's own components (data grid, combobox, dialog, card header,
skeletons) and its spacing, colour and type tokens. Their wording follows the External
Reporting Board's (XRB) terms (revenue, expenses, net assets, reporting tier) and plain English
as the government's style guide asks for it.

14 measures, 8 of them **signals** with a "worth a look" and a "priority" level (`SIGNALS` in
the script holds the thresholds, and "About these measures" on the pages lists them):

* **Money.** Total revenue; change in revenue; *net assets growing faster than expenses* (over
  3 years); *net assets compared with annual expenses*; *current assets compared with current
  liabilities*.
* **Activity.** Revenue from goods, services and commercial activities; *years with little or
  no activity*; funds spent overseas.
* **Governance.** *Revenue per officer* (3 or fewer officers); officers leaving each year;
  officers shared with other charities.
* **Annual returns.** *Late or missing annual returns*; *totals that are blank or do not add
  up*; *modified audit opinions*.

Three things it does on purpose:

* **Reporting tier from expenses.** A charity's reporting tier is worked out from its annual
  expenses and the XRB's limits, not read off its annual return: hundreds of small charities
  tick Tier 1, and older returns carry no tier. Where the two differ, the profile says so.
* **When a return was filed.** The feed has no filing date, only when a return was last changed,
  which moves whenever a return is corrected. The register numbers returns in the order they
  arrive, so the script takes the middle change date of the 100 returns numbered either side.
  Against the returns that carry an approval date it lands within a few days.
* **No officer's name is kept.** Shared boards are found by matching names, which the script
  hashes as it reads them. The register has no id for a person, so a match may be two people:
  the pages say so, and names on more than 40 boards are left out.

Like the annual return checks, the results never reach the public site: a measure is a reason
to look, not a finding. Setup: run `supabase/migrations/20261124000000_intelligence.sql`, then
the workflow once (about 10 minutes).

To try the pages with no database: `uv run scripts/intelligence.py --dry-run .intel-preview`,
then `npm run dev` and open `http://localhost:5173/admin/intelligence`. The dev server serves that
folder to the pages with no sign-in; it is never part of a build, and never in git. Add
`--raw feed.json.gz` to keep the feed in a file and skip the download next time.

## When the jobs run, and how they say who they are

The jobs read the register in the small hours, New Zealand time, when it is quiet. GitHub's
clock is UTC and ignores daylight saving, so each job runs an hour later in summer:

| Job | When (UTC) | In New Zealand |
| --- | --- | --- |
| Annual return checks | Sunday 12:00 | Monday, midnight (1am in summer) |
| Intelligence | Sunday 13:00 | Monday, 1am (2am in summer) |
| Sync | Every day 14:00 | 2am (3am in summer) |
| Full sync | Saturday 15:30 | Sunday, 3:30am (4:30am in summer) |

Every request names this project in its `User-Agent` header. Requests to the Charities Register's
data feed can also carry an email address, so that its operator can write to you rather than
block a job. Save it as `REGISTER_CONTACT`:

* **GitHub:** Settings → Secrets and variables → Actions → New repository secret. A secret, not
  a variable: this repository's Action logs are public, and a secret is hidden in them.
* **Your own computer:** `setx REGISTER_CONTACT you@example.org`, then open a new terminal.

The address then goes in the `User-Agent` and `From` headers of requests to the data feed
(`www.odata.charities.govt.nz`), and nowhere else: not to LINZ, Photon, Stats NZ or the register's
website, and it is not part of the site that visitors load.

## Data licences

* **Charity data:** © Charities Services, licensed under CC BY 3.0 NZ.
* **Address points:** from LINZ, licensed under CC BY 4.0.
* **Region and district boundaries:** © Stats NZ – Tatauranga Aotearoa, licensed under CC BY 4.0.
* **Basemap:** OpenFreeMap, using © OpenMapTiles and © OpenStreetMap contributors data.

The map shows all of these credits in its attribution control.

