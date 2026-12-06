# Learning log

## 1. The whole project

**Goal:** answer two business questions for TheLook, a made-up online clothing store.
- **Revenue:** how much money has been earned, and how much is still pending?
- **Customer health:** who buys, how much, how often, and who has stopped?

**Tools:** BigQuery stores the data and runs the queries. dbt manages the SQL: build order, tests, documentation. Git records history.

**How we build it (in layers):**

```
raw tables -> sources -> staging -> intermediate -> marts
              (done)     (done)     (done)          (done)
```

| Layer | Job | Built as |
|---|---|---|
| source | Say where the raw data is | nothing is built |
| staging | One model per raw table: pick and rename columns | view |
| intermediate | Join or summarise staging models | view |
| marts | Final tables people query | table |

## 2. How the files connect

```
stg order_items -> int_order_items__grouped_by_order -+-> fct_orders
stg orders ------------------------------------------+
stg orders + int_order_items__grouped_by_order -> int_orders__grouped_by_customer
stg users + int_orders__grouped_by_customer -> dim_customers
stg order_items + stg products -> fct_order_items
```

Suggested reading order: staging, `int_order_items__grouped_by_order`, `fct_orders`, `int_orders__grouped_by_customer`, `dim_customers`, `fct_order_items`, then the tests.

## 3. Each file: where it is and why

### Settings
| File | Purpose |
|---|---|
| `dbt_project.yml` | Project rulebook: name, folders, view or table per layer |
| `~/.dbt/profiles.yml` (outside the project) | Where to build and how to log in. `dataset: dbt_dev` is why models go there |
| `pyproject.toml`, `uv.lock` | Python tools the project needs, with exact versions |
| `.gitignore` | Files Git must not record |

### `packages.yml`
Lists packages to install. `dbt deps` downloads them into `dbt_packages/` (ignored by Git) and writes `package-lock.yml` (committed, so everyone gets the same versions). We use `dbt-labs/dbt_utils`, called as `dbt_utils.<name>`. Its `accepted_range` test replaced our hand-written singular test for negative prices (plus `not_null`), so that rule is now two lines of YAML.

### `macros/`
| File | Purpose |
|---|---|
| `days_since.sql` | Reusable SQL: whole days between today and a date column. Called as `{{ days_since('ordered_at') }}`; dbt replaces the call with `date_diff(current_date(), date(ordered_at), day)` before BigQuery sees it. Used in `dim_customers` and `quality_stale_open_orders` |

Macro syntax: `{% macro name(argument) %} ... {% endmacro %}`. `{% %}` is an instruction to dbt; `{{ }}` inserts a value. Only write a macro for real repetition. Compiled output is in `target/compiled/`, which shows what a macro became.

### `seeds/`
| File | Purpose |
|---|---|
| `item_status_groups.csv` | Small table: each item status and its revenue group (earned, pending, not_revenue). Loaded with `dbt seed`, read with `ref('item_status_groups')` |

### `models/staging/thelook/`
| File | One row per | Purpose |
|---|---|---|
| `_thelook__sources.yml` | | Declares the 4 raw tables, so SQL can use `source()` |
| `_thelook__models.yml` | | Descriptions and tests for staging models |
| `stg_thelook__users.sql` | customer | Who they are and where |
| `stg_thelook__orders.sql` | order | Who ordered, when, status |
| `stg_thelook__order_items.sql` | item in an order | Price and item status |
| `stg_thelook__products.sql` | product | What was bought, cost and retail price |

Every staging model has the same shape: `source` CTE (read), `renamed` CTE (pick and rename), final `select`.

### `models/intermediate/`
**`int_order_items__grouped_by_order.sql`**: one row per order, with item count, earned revenue and pending revenue.

| Code | Meaning |
|---|---|
| `ref('stg_thelook__order_items')` | Read my staging model; dbt builds it first |
| `group by order_id` | Squash all items of an order into one row |
| `count(*)` | Number of items, any status |
| `case when ... then sale_price else 0 end` | Use the price only if the condition is true |
| `sum(...)` | Add those values up within the order |

**Revenue rule, now driven by a seed:** the groups live in `seeds/item_status_groups.csv`. The model joins each item to its group (`joined` step), then `grouped` only adds up `earned` and `pending`. Changing a rule means editing one CSV line, then `dbt seed` and `dbt build`. A test checks that every item status exists in the seed, so a new status cannot silently drop out of revenue.

**Original rule:** `Complete` = earned. `Shipped` and `Processing` = pending. `Cancelled` and `Returned` = neither. The data we looked at has no payment method, so earned and pending are kept separate.

**`int_orders__grouped_by_customer.sql`**: one row per customer who placed any order, of any status.
- **Kept order:** an order holding earned or pending money. Kept orders drive revenue and recency.
- **Cancelled and returned orders are counted separately**, because they show behaviour (intent, dissatisfaction). They add no revenue.
- `countif(condition)` counts rows meeting a condition. `max(case when is_kept then ordered_at end)` takes the latest date among kept orders only.
- `left join` from orders keeps an order even if it has no item rows.
- `_int__models.yml`: descriptions and ID tests for the intermediate models.

| Column | Meaning |
|---|---|
| `total_order_count` | all orders |
| `order_count` | kept orders |
| `cancelled_order_count`, `returned_order_count` | by status |
| `last_ordered_at` | latest kept order (drives customer status) |
| `last_any_order_at` | latest order of any status |

### `models/marts/core/` (tables, the final answers)
A **fact** table records events (orders, items). A **dimension** table describes things (customers).

| File | One row per | Answers | Code to notice |
|---|---|---|---|
| `fct_orders.sql` | order | Revenue per order and over time | `left join` keeps every order; `coalesce(x, 0)` turns empty into 0 |
| `fct_order_items.sql` | item | Which products, brands, categories sell | `item_margin` = price - cost, for **all** statuses, so filter by status before summing |
| `dim_customers.sql` | registered customer | Who is active, at risk, lapsed | `date_diff` counts days; `case` assigns the status |
| `_core__models.yml` | | Descriptions and tests | `relationships` from orders to customers |

**Customer status (thresholds are my assumption, to be confirmed):** never_ordered = no orders at all; no_kept_orders = ordered, but everything cancelled or returned; otherwise by days since last kept order: active <= 90, at_risk 91 to 180, lapsed > 180. It depends on today's date, and updates only when the table is rebuilt.

### `models/marts/customer/` and `models/marts/quality/`
Marts subfolders group tables by business area. `core` is shared by everyone.

| File | One row per | Purpose | Code to notice |
|---|---|---|---|
| `customer/customer_health_by_traffic_source.sql` | traffic source | Which channels bring buyers who stay; cancellation and return rates | `countif` counts rows meeting a condition; `safe_divide` avoids divide-by-zero errors |
| `quality/quality_stale_open_orders.sql` | stuck order | Orders still Shipped or Processing after 30 days (assumed limit) | `where` filters rows |

Each folder has a `.yml` file with a description and ID tests. A **test** passes or fails; a **quality model** lists problem records to follow up.

### `tests/` (singular tests: return bad rows)
| File | Checks |
|---|---|
| `assert_revenue_matches_between_facts.sql` | Earned revenue is the same by order and by item |

## 3b. Design decision: keep cancelled and returned orders
Revenue should exclude them, but customer behaviour should not. Different questions need different measures: all orders (interest), kept orders (revenue), last kept order (recency), cancel and return counts (satisfaction). First version dropped them and mislabelled customers whose orders were all cancelled as `never_ordered`.

## 3c. Variables
`vars:` in `dbt_project.yml` holds business numbers: `active_days` (90), `at_risk_days` (180), `stale_order_days` (30), `incremental_lookback_days` (3). SQL reads them with `{{ var('active_days') }}`. To change a threshold, edit one line; no SQL changes. Verified: results were identical after moving the numbers out.

## 3d. Incremental models: tried, blocked by BigQuery sandbox
An incremental model builds the full table once, then later runs process only recent rows and `merge` them in (`is_incremental()`, `unique_key`, `{{ this }}`). I wrote `fct_daily_sales` and its first (full) run worked, but the second run failed: "DML queries are not allowed in the free tier", because this project has no billing account. A second attempt with `insert_overwrite` and `copy_partitions` (replace whole date partitions instead of MERGE) also failed with the same DML error, and the sandbox also drops table partitions older than 60 days. Parked until billing is enabled (a decision for the project owner). Snapshots need DML too. Lesson: a warehouse's plan limits can block dbt features.

## 3e. Finishing work
- **Docs:** every model and column has a description in its `.yml`; `dbt docs generate` builds the catalogue and `dbt docs serve` browses it, including the lineage graph.
- **SQLFluff:** `.sqlfluff` sets the BigQuery dialect and the dbt templater; `sqlfluff lint` reports style problems, `sqlfluff fix` repairs most. Style changes must not change results: we compared revenue totals before and after.
- **Prod target:** a second output in `profiles.yml` with `dataset: dbt_prod`. `dbt build --target prod` builds the same code there.
- **CI:** `.github/workflows/ci.yml` runs on GitHub's machines. It has no credentials, so it can only parse and lint (`ci/profiles.yml` is a placeholder; `ci/sqlfluff.cfg` uses plain Jinja mode because dbt mode needs a connection). Lesson: a Jinja example inside a macro file's comment gets executed by SQLFluff.
- **Examples folder:** incremental and snapshot designs, kept outside `models/` so they cannot break the build.
- **README:** the page visitors read first: purpose, architecture, decisions, limitations, how to run.

## 4. Words to remember
| Word | Meaning |
|---|---|
| model | A `.sql` file with one `select` |
| view / table | Saved query / stored results |
| materialization | How dbt saves a model |
| source() | Points to a raw table dbt did not build |
| ref() | Points to another model and sets build order |
| CTE | A named temporary result (`with x as (...)`) |
| grain | What one row means |
| aggregate | Summarise many rows into fewer |
| variable | A named setting in `dbt_project.yml`, read with `var()` |
| target | Which output of a profile to use (dev or prod) |
| CI | Automatic checks that run on every push |
| incremental | A model that adds or updates only recent rows after the first build |
| DML | SQL that changes existing rows (merge, insert, delete) |
| package | A shared bundle of macros, tests and models you install with `dbt deps` |
| macro | Reusable SQL with blanks (arguments) that dbt fills in |
| Jinja | The templating language inside `{{ }}` and `{% %}` |
| seed | A small CSV in the project that dbt loads as a table |
| join | Match rows of two tables on a shared column |
| test | A rule the data must follow; fails if rows break it |
| dev / prod | Practice area / trusted version |

## 5. Commands
| Command | Does |
|---|---|
| `uv run dbt debug` | Checks setup and connection |
| `uv run dbt parse` | Checks the project can be read |
| `uv run dbt run --select NAME` | Builds models |
| `uv run dbt test --select NAME` | Runs tests |
| `uv run dbt deps` | Installs the packages listed in `packages.yml` |
| `uv run dbt seed` | Loads CSV files from `seeds/` into BigQuery |
| `uv run dbt build` | Builds and tests in dependency order |
| `git add`, `git commit`, `git push` | Choose, save, upload |

## 6. Tracing a failed test
FAIL line -> "compiled code at" file -> run that query in BigQuery -> find the cause -> fix -> rerun.

## 7. Things that confused me
- **Why no rows shown for a view?** A view stores only the query. Query it to see rows.
- **Why is `with` written once?** It opens the list of CTEs; commas add more.
- **U and M in VS Code?** Git: untracked (new) and modified.
- **Why is there no code in my tab?** The editor can show an old copy. A dot means unsaved.
- **Why nothing on GitHub?** Commits are local until pushed. A **remote** (`origin`) is the online copy; `git push` uploads to it.
- **Normal push vs force push:** a normal push adds commits; a force push replaces the online history. I used one once to replace the starter template. Avoid it on shared projects.
