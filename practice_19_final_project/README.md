# Shop Analytics Platform in Microsoft Fabric

## 1. Project overview

This project implements an automated retail analytics platform in Microsoft Fabric using the Medallion architecture (Bronze, Silver and Gold). It integrates PostgreSQL ShopDB data with official National Bank of Ukraine (NBU) exchange rates and provides a Power BI Direct Lake semantic model for sales analysis in Ukraine and Poland.

## 2. Architecture

```mermaid
flowchart TD
    PG[PostgreSQL ShopDB] --> B[lh_bronze]
    NBU[NBU REST API] --> B
    B --> S[lh_silver]
    S --> G[lh_gold]
    G --> M[sm_shop_analytics - Direct Lake]
```

All components are located in one Fabric workspace. Lakehouse tables use Delta format and the `dbo` schema.

## 3. Bronze layer

`pl_bronze_load` loads 17 PostgreSQL tables using a metadata-driven approach. A Lookup reads `dbo.load_control`, a Filter selects active tables, and a sequential ForEach with a Switch selects the full or incremental Copy activity. `nb_bronze_finalize` adds technical metadata and updates the control table after successful copying.

### Control table

| Column | Purpose |
|---|---|
| source_schema | Source schema |
| source_table | Source table name |
| target_table | Bronze destination table |
| load_type | Full or incremental loading |
| watermark_column | Timestamp used for incremental extraction |
| last_watermark | Last successfully processed watermark |
| is_active | Enables or disables loading |
| last_loaded_at | Last successful load timestamp |
| last_rows | Rows copied during the last load |

Fourteen tables use full overwrite loading. Three use incremental append loading:

| Table | Watermark column |
|---|---|
| customers | updated_at |
| orders | updated_at |
| order_status_history | changed_at |

Incremental extraction selects records newer than the stored watermark. Updated records are appended to Bronze and deduplicated in Silver. This reduces repeated extraction of large tables, particularly order_status_history (3,024,900 records).

The raw tables contain `_source_table` and `_ingested_at` technical columns. The metadata configuration supports enabling, disabling and adding source tables without changing the Bronze pipeline logic. New tables also require primary key metadata for Silver processing.

### NBU exchange rates

`pl_bronze_nbu_load` obtains the order date range and retrieves USD and PLN exchange rates from the NBU REST API. `nb_bronze_nbu_finalize` combines the staging tables into `dbo.nbu_exchange_rates`.

- Source: https://bank.gov.ua/NBU_Exchange/exchange_site
- Historical range: 2023-12-31 to 2025-12-31
- 732 dates and 1,464 exchange rate records

## 4. Silver layer

`pl_silver_load` executes `nb_silver_transform`.

The notebook reads active table metadata and `dbo.primary_key_metadata`, trims strings, removes records with null primary keys, deduplicates by business key and retains the latest version using the watermark and ingestion timestamp where applicable. Existing Delta tables are updated using MERGE; missing tables are created on the first run.

Exchange rates are standardized to `rate_date`, `currency_code` and `rate_to_uah`, with one valid rate per date and currency. All 17 ShopDB tables and the exchange rate table are available in Silver.

`nb_silver_validation` checks record counts, key uniqueness and monetary totals. Repeated execution with unchanged input produced identical counts and totals.

## 5. Gold layer

`pl_gold_load` executes `nb_gold_transform`, creating six dimensions and two fact tables. Stable surrogate keys are generated using `xxhash64` for business dimensions and YYYYMMDD integer keys for dates. Delta MERGE is used for subsequent updates.

### Star schema

```mermaid
flowchart TD
    D[dim_date] --> FS[fact_sales]
    C[dim_customer] --> FS
    P[dim_product] --> FS
    G[dim_geography] --> FS
    R[dim_carrier] --> FS
    O[dim_order_profile] --> FS
    D --> FP[fact_payments]
    C --> FP
```

| Table | Grain / purpose | Validated rows |
|---|---|---:|
| dim_date | One calendar date | 732 |
| dim_customer | One customer; country, registration and age attributes | 173,553 |
| dim_product | One product; brand and category hierarchy | 2,342 |
| dim_geography | One city; region, country and currency | 18,762 |
| dim_carrier | One carrier | 2 |
| dim_order_profile | One payment method, installment count and delivery type combination | 14 |
| fact_sales | One order-product line | 944,516 |
| fact_payments | One payment or refund transaction | 762,246 |

Sales local amounts are calculated as quantity multiplied by unit price. Reconciliation against all Silver orders confirmed that no additional VAT calculation was required. Delivery geography is derived from the customer address or pickup point, depending on delivery type.

Payment refunds are stored as negative amounts. Failed payment transactions are retained; successful net payment analysis must filter by payment status.

### Currency conversion

Both facts store local currency amounts and USD amounts. Ukraine uses UAH and Poland uses PLN. Exchange rates are matched to the order date for sales and transaction date for payments.

`amount_usd = amount_local * local_to_uah / usd_to_uah`

UAH-to-UAH is 1. USD amounts are rounded to two decimal places at transaction-line level.

Manual sales conversion examples for 2024-01-01:

| Order | Local amount | Local-to-UAH | USD-to-UAH | USD amount |
|---|---:|---:|---:|---:|
| 16 | 1,918.00 UAH | 1 | 38.002 | 50.47 |
| 183 | 2,249.00 PLN | 9.6796 | 38.002 | 572.85 |

## 6. Power BI semantic model

`sm_shop_analytics` is a Direct Lake semantic model based on the eight Gold tables. It contains eight active one-to-many relationships with single-direction filtering from dimensions to facts. Date and customer dimensions are shared by both facts. There is no direct fact-to-fact relationship.

Five DAX measures were implemented and compared against independent SQL queries:

| Measure | Business rule | Validated result |
|---|---|---:|
| Revenue USD | Sum of USD sales amounts for received orders | $299,571,387.06 |
| Order Count | Distinct order IDs across all statuses | 475,195 |
| Average Check USD | Revenue divided by distinct received orders | $723.67 |
| Units Sold | Quantity for received orders | 884,743 |
| Cancellation Share | Distinct cancelled orders divided by all distinct orders | 9.52% |

The `received` status is used as the project's definition of completed sales. All five DAX results match SQL at the displayed precision.

## 7. Orchestration

The master pipeline `pl_master_load` invokes the four child pipelines sequentially:

```mermaid
flowchart TD
    B[pl_bronze_load] -->|Success| N[pl_bronze_nbu_load]
    N -->|Success| S[pl_silver_load]
    S -->|Success| G[pl_gold_load]
    B -->|Failure| FB[Fail_Bronze_Load]
    N -->|Failure| FN[Fail_Bronze_NBU_Load]
    S -->|Failure| FS[Fail_Silver_Load]
    G -->|Failure| FG[Fail_Gold_Load]
```

Legacy Invoke pipeline activities are used because all child pipelines are in the same workspace and the newer activity required an additional connection. Wait on completion and success dependencies ensure sequential execution. Stage-specific Fail activities provide clear error messages.

The master pipeline completed successfully and has a daily schedule. Child pipelines are intended to run through the master pipeline. The proposed retry policy is two retries with a 30-second interval; the final configuration of all Bronze Copy activities has not been independently confirmed.

## 8. Validation results

| Test | Result |
|---|---|
| All 17 PostgreSQL tables and NBU rates loaded | Passed |
| Bronze technical metadata populated | Passed |
| Silver key uniqueness and null-key checks | Passed |
| Silver repeated-run counts and sums | Passed |
| Gold key uniqueness and null-key checks | Passed |
| Gold referential integrity across eight relationships | Passed; zero unmatched rows |
| Gold local sales reconciliation | Passed; zero mismatched orders |
| Manual USD conversion for both countries | Passed for two selected sales lines |
| Gold repeated-run counts and sums | Passed |
| DAX versus SQL | Passed for all five measures |
| End-to-end master pipeline execution | Succeeded |
| Daily schedule configuration | Completed |
| Separate metadata disable/addition execution tests | Not executed |
| Before/after comparison for repeated full master execution | Not separately verified |
| Final Bronze Copy retry configuration | Not confirmed |

Gold sales local totals reconcile exactly with Silver: 10,226,123,011.00 UAH and 391,743,762.58 PLN. Gold validation is implemented in `nb_gold_validation`.

## 9. Implementation decisions and limitations

- Full loading is used where a suitable update watermark is unavailable; incremental loading is used for three timestamped tables.
- Silver and Gold use MERGE for inserts and updates; source hard-delete propagation is not implemented.
- Incremental Bronze may contain multiple versions of business records. Silver deduplication handles these versions.
- The current implementation is designed for the supplied historical dataset. Future payment dates outside the order-date exchange rate range would require extending rate extraction.
- Validation notebooks are separated from scheduled transformation notebooks.
- Credentials are managed through Fabric connections and must not be included in exported repository files.

## 10. Repository structure

Proposed submission layout (exports and screenshots to be added):

```text
README.md
.gitignore
notebooks/
    nb_bronze_finalize.ipynb
    nb_bronze_nbu_finalize.ipynb
    nb_bronze_validation.ipynb
    nb_silver_transform.ipynb
    nb_silver_validation.ipynb
    nb_gold_transform.ipynb
    nb_gold_validation.ipynb
pipelines/
    pl_bronze_load.json
    pl_bronze_nbu_load.json
    pl_silver_load.json
    pl_gold_load.json
    pl_master_load.json
screenshots/
```

Include the metadata initialization utilities and `pl_inspect_keys` export if needed to reproduce the initial setup. Required screenshots include the successful master run, semantic model relationships and control table after loading. Additional validation screenshots can be included as supporting evidence.
