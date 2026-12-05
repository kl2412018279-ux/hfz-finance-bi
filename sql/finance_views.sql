/* =====================================================================
   HFZ Finance BI - SQL semantic layer
   Source database: AdventureWorksDW2022 (Microsoft sample)
   Creates clean views in schemas fin / sales and a security table in sec.
   Run in SSMS against a local SQL Server. Each GO must be on its own line.
   ===================================================================== */

USE AdventureWorksDW2022;
GO
CREATE SCHEMA fin;
GO
CREATE SCHEMA sales;
GO
CREATE SCHEMA sec;
GO

/* ---------- Date: friendly column names ---------- */
CREATE OR ALTER VIEW fin.DimDate AS
SELECT DateKey,
       FullDateAlternateKey      AS [Date],
       CalendarYear              AS [Year],
       CalendarQuarter           AS [Quarter No],
       'Q' + CAST(CalendarQuarter AS varchar(1)) AS [Quarter],
       MonthNumberOfYear         AS [Month No],
       LEFT(EnglishMonthName, 3) AS [Month],
       FiscalYear                AS [Fiscal Year]
FROM dbo.DimDate;
GO

/* ---------- Account: parent-child hierarchy flattened to 4 levels (recursive CTE) ---------- */
CREATE OR ALTER VIEW fin.DimAccount AS
WITH h AS (
    SELECT AccountKey, AccountType, 1 AS Lvl,
           CAST(AccountDescription AS nvarchar(100)) AS L1,
           CAST(NULL AS nvarchar(100)) AS L2,
           CAST(NULL AS nvarchar(100)) AS L3,
           CAST(NULL AS nvarchar(100)) AS L4,
           CAST(AccountDescription AS nvarchar(100)) AS Account
    FROM dbo.DimAccount
    WHERE ParentAccountKey IS NULL
    UNION ALL
    SELECT c.AccountKey, c.AccountType, h.Lvl + 1, h.L1,
           CAST(CASE WHEN h.Lvl = 1 THEN c.AccountDescription ELSE h.L2 END AS nvarchar(100)),
           CAST(CASE WHEN h.Lvl = 2 THEN c.AccountDescription ELSE h.L3 END AS nvarchar(100)),
           CAST(CASE WHEN h.Lvl = 3 THEN c.AccountDescription ELSE h.L4 END AS nvarchar(100)),
           CAST(c.AccountDescription AS nvarchar(100))
    FROM dbo.DimAccount c
    JOIN h ON c.ParentAccountKey = h.AccountKey
)
SELECT AccountKey,
       Account,
       AccountType              AS [Account Type],
       Lvl                      AS [Level],
       L1                       AS [Account L1],
       COALESCE(L2, L1)         AS [Account L2],
       COALESCE(L3, L2, L1)     AS [Account L3],
       COALESCE(L4, L3, L2, L1) AS [Account L4]
FROM h;
GO

/* ---------- Organization: flattened, Region column used for row-level security ---------- */
CREATE OR ALTER VIEW fin.DimOrganization AS
WITH h AS (
    SELECT OrganizationKey, 1 AS Lvl,
           CAST(OrganizationName AS nvarchar(100)) AS L1,
           CAST(NULL AS nvarchar(100)) AS L2,
           CAST(NULL AS nvarchar(100)) AS L3,
           CAST(OrganizationName AS nvarchar(100)) AS Org
    FROM dbo.DimOrganization
    WHERE ParentOrganizationKey IS NULL
    UNION ALL
    SELECT c.OrganizationKey, h.Lvl + 1, h.L1,
           CAST(CASE WHEN h.Lvl = 1 THEN c.OrganizationName ELSE h.L2 END AS nvarchar(100)),
           CAST(CASE WHEN h.Lvl = 2 THEN c.OrganizationName ELSE h.L3 END AS nvarchar(100)),
           CAST(c.OrganizationName AS nvarchar(100))
    FROM dbo.DimOrganization c
    JOIN h ON c.ParentOrganizationKey = h.OrganizationKey
)
SELECT OrganizationKey,
       Org                  AS Organization,
       COALESCE(L2, L1)     AS Region,
       COALESCE(L3, L2, L1) AS Country
FROM h;
GO

/* ---------- Department and Scenario ---------- */
CREATE OR ALTER VIEW fin.DimDepartment AS
SELECT DepartmentGroupKey, DepartmentGroupName AS Department
FROM dbo.DimDepartmentGroup;
GO

CREATE OR ALTER VIEW fin.DimScenario AS
SELECT ScenarioKey, ScenarioName AS Scenario
FROM dbo.DimScenario;
GO

/* ---------- Finance fact with P&L sign (revenue +, expenditure -) ---------- */
CREATE OR ALTER VIEW fin.FactFinance AS
SELECT f.FinanceKey, f.DateKey, f.OrganizationKey, f.DepartmentGroupKey,
       f.ScenarioKey, f.AccountKey, f.Amount,
       CASE a.AccountType
            WHEN 'Revenue'      THEN  f.Amount
            WHEN 'Expenditures' THEN -f.Amount
            ELSE 0
       END AS [PnL Amount]
FROM dbo.FactFinance f
JOIN dbo.DimAccount a ON a.AccountKey = f.AccountKey;
GO

/* ---------- Sales ---------- */
CREATE OR ALTER VIEW sales.DimProduct AS
SELECT p.ProductKey,
       p.EnglishProductName AS Product,
       COALESCE(s.EnglishProductSubcategoryName, 'Other') AS Subcategory,
       COALESCE(c.EnglishProductCategoryName, 'Other')    AS Category
FROM dbo.DimProduct p
LEFT JOIN dbo.DimProductSubcategory s ON s.ProductSubcategoryKey = p.ProductSubcategoryKey
LEFT JOIN dbo.DimProductCategory    c ON c.ProductCategoryKey    = s.ProductCategoryKey;
GO

CREATE OR ALTER VIEW sales.DimTerritory AS
SELECT SalesTerritoryKey,
       SalesTerritoryRegion  AS Territory,
       SalesTerritoryCountry AS Country,
       SalesTerritoryGroup   AS [Territory Group]
FROM dbo.DimSalesTerritory;
GO

CREATE OR ALTER VIEW sales.FactInternetSales AS
SELECT SalesOrderNumber, SalesOrderLineNumber,
       OrderDateKey     AS DateKey,
       ProductKey, CustomerKey, SalesTerritoryKey,
       OrderQuantity    AS Quantity,
       SalesAmount      AS [Sales Amount],
       TotalProductCost AS [Product Cost]
FROM dbo.FactInternetSales;
GO

/* ---------- Security mapping for dynamic RLS (demo users) ---------- */
CREATE TABLE sec.UserRegion (
    UserEmail nvarchar(200) NOT NULL,
    Region    nvarchar(100) NOT NULL
);
INSERT INTO sec.UserRegion (UserEmail, Region) VALUES
('na.manager@hfz-demo.com',   'North America Operations'),
('eu.manager@hfz-demo.com',   'European Operations'),
('apac.manager@hfz-demo.com', 'Pacific Operations');
GO

/* ---------- Quick checks ---------- */
SELECT DISTINCT Region FROM fin.DimOrganization;
SELECT [Account Type], COUNT(*) AS Accounts FROM fin.DimAccount GROUP BY [Account Type];
