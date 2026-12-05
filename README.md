# HFZ Finance BI

Finance and sales reporting for a sample manufacturer: **P&L, Budget vs Actual, Sales and regional drill-down**, built on **SQL Server and Power BI**, with **dynamic row-level security** so each regional manager sees only their own region.

![Overview page](screenshots/01-overview.png)

**Skills:** SQL views · recursive CTEs (hierarchy flattening) · star schema · DAX · time intelligence · calculation groups · drill-through · decomposition tree · dynamic RLS · performance tuning · Power BI Project (PBIP) + Git · Power BI Service

---

## The business problem

Finance managers want one place to answer:

- How much profit did we make, and is it growing?
- Did we hit the budget? Which departments caused the gap?
- Which products and markets drive sales?
- Each regional manager should see **only their region**, from the same report.

## Architecture

```mermaid
flowchart LR
  A[(SQL Server 2025<br/>AdventureWorksDW2022)] --> B[SQL views<br/>fin / sales / sec schemas]
  B --> C[Power BI semantic model<br/>star schema, Import mode]
  C --> D[DAX measures<br/>+ calculation group]
  C --> E[Dynamic RLS<br/>UserRegion table]
  D --> F[Report: 6 pages]
  F --> G[Power BI Service<br/>My workspace]
```

## Data model

Two fact tables in a star schema:

| Fact | Dimensions |
|---|---|
| **Finance** (Actual and Budget P&L amounts) | Date, Account, Organization, Department, Scenario |
| **Sales** (internet sales orders) | Date, Product, Territory |

Plus `_Measures` (all measures), `Time Intelligence` (calculation group) and `UserRegion` (hidden, security mapping).

![Model](screenshots/02-model.png)

### SQL layer (`sql/finance_views.sql`)

- Clean views with business-friendly names instead of raw tables.
- **Recursive CTEs** flatten the parent-child **account** and **organisation** hierarchies into fixed levels (Account L1-L4, Region, Country), which Power BI can drill.
- A **P&L sign** column: revenue positive, expenditure negative, so profit is a simple sum.
- `sec.UserRegion` maps user emails to regions for row-level security.

## Report pages

| Page | What it shows |
|---|---|
| **Overview** | KPI cards (profit, revenue, net margin, YoY), rolling 12-month profit trend, revenue vs expenses, profit by region |
| **P&L** | Expandable profit & loss statement by year, with negatives in red |
| **Budget vs Actual** | 2011 actual vs budget by month, variance waterfall by department, variance table with icons |
| **Sales** | Sales, gross margin, orders, YoY; sales by category; decomposition tree (region → country → category → subcategory) |
| **Region Detail** | Drill-through page: right-click a region anywhere to see its countries and trend |
| **Time Analysis** | Calculation group: Current / YTD / Last Year / YoY % for any measure |

## DAX highlights (`dax/measures.dax`)

- Actual, Budget, Variance, Variance %, Revenue, Expenses, Net Margin %
- Time intelligence: YTD, Last Year, YoY %, rolling 12 months
- Sales, Gross Profit, Gross Margin %, Orders, Sales YoY %
- **Calculation group** `Time Intelligence`: four items written once, working with every measure (with a dynamic format string for YoY %)

## Row-level security

Role **Regional Manager** filters the Organization and Territory tables using the signed-in user's email:

```DAX
[Region] = LOOKUPVALUE ( UserRegion[Region], UserRegion[UserEmail], USERPRINCIPALNAME() )
```

The Territory table uses different region names (`Europe` vs `European Operations`), so its rule translates them with `SWITCH`. Role **Finance HQ** sees everything.

Tested with *View as* for each demo user:

![RLS test](screenshots/07-rls-europe.png)

> Note: in the Power BI Service the workspace owner always sees all data. RLS applies to viewers the report is shared with.

## Performance tuning

Measured with Performance Analyzer before and after tuning:

| | Before | After | Change |
|---|---|---|---|
| Model file size | 1,449 KB | 1,273 KB | **−12%** |
| Slowest visual ("Profit – rolling 12 months") | 428 ms | 251 ms | **−41%** |

What changed:

1. Turned off **Auto date/time**. A proper Date table already exists, so the hidden per-column calendars were wasted memory.
2. Removed columns no visual or measure uses (`CustomerKey`, `SalesOrderLineNumber`, `Level`).
3. Changed the rolling-12-month chart from **daily** points (~1,400) to **monthly** (~48). The trend looks the same and computes far less.

## Things that broke and how I fixed them

- **Database restore failed:** the `.bak` was *moved* from Downloads and kept permissions only my user could read. `icacls /reset` gave it the folder's normal permissions so the SQL Server service could read it.
- **"Incorrect syntax near VIEW":** a lost `GO` glued two `CREATE VIEW` statements into one batch. Each view must be in its own batch.
- **Budget only exists for 2010–2011** in the sample, so the Budget vs Actual page is locked to 2011 and other years use year-over-year comparison.
- **Two region naming schemes** (finance vs sales) meant RLS needed a translation step on the Territory table.

## Known limitations

- 2014 is a partial year (data ends in January 2014).
- Scheduled refresh in the Power BI Service would need an **on-premises data gateway**, because the source is a local SQL Server.
- Currency is USD, as in the Microsoft sample.

## Repository layout

```
hfz-finance-bi/
├── HFZ-Finance-BI.pbip              ← open this in Power BI Desktop
├── HFZ-Finance-BI.Report/           ← report pages and visuals (text)
├── HFZ-Finance-BI.SemanticModel/    ← tables, measures, relationships, RLS (TMDL text)
├── sql/finance_views.sql
├── dax/measures.dax
└── screenshots/
```

## How to run it

1. Install SQL Server Developer and SSMS, and restore **AdventureWorksDW2022.bak** from Microsoft's sample releases.
2. Run `sql/finance_views.sql` in SSMS.
3. Open `HFZ-Finance-BI.pbip` in Power BI Desktop → **Refresh**.

## Demo video

_Add your link here._

---

*Built with Microsoft's AdventureWorksDW sample data. "HFZ" is a fictional demo name.*
