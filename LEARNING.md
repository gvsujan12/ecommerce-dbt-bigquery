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

**Revenue rule:** `Complete` = earned. `Shipped` and `Processing` = pending. `Cancelled` and `Returned` = neither. The data we looked at has no payment method, so earned and pending are kept separate.

**`int_orders__grouped_by_customer.sql`**: one row per customer with at least one kept order (an order still holding earned or pending money).
- `inner join`: keep only rows that match on both sides.
- `where`: drops fully cancelled or returned orders.
- `min` / `max` of `ordered_at`: first and latest order.
- `_int__models.yml`: descriptions and ID tests for the intermediate models.

### `models/marts/core/` (tables, the final answers)
A **fact** table records events (orders, items). A **dimension** table describes things (customers).

| File | One row per | Answers | Code to notice |
|---|---|---|---|
| `fct_orders.sql` | order | Revenue per order and over time | `left join` keeps every order; `coalesce(x, 0)` turns empty into 0 |
| `fct_order_items.sql` | item | Which products, brands, categories sell | `item_margin` = price - cost, for **all** statuses, so filter by status before summing |
| `dim_customers.sql` | registered customer | Who is active, at risk, lapsed | `date_diff` counts days; `case` assigns the status |
| `_core__models.yml` | | Descriptions and tests | `relationships` from orders to customers |

**Customer status (my assumed thresholds, to be confirmed):** active = last kept order within 90 days; at_risk = 91 to 180; lapsed = over 180; never_ordered = no kept order. It depends on today's date, and updates only when the table is rebuilt.

### `models/marts/customer/` and `models/marts/quality/`
Marts subfolders group tables by business area. `core` is shared by everyone.

| File | One row per | Purpose | Code to notice |
|---|---|---|---|
| `customer/customer_health_by_traffic_source.sql` | traffic source | Which channels bring buyers who stay | `countif` counts rows meeting a condition; `safe_divide` avoids divide-by-zero errors |
| `quality/quality_stale_open_orders.sql` | stuck order | Orders still Shipped or Processing after 30 days (assumed limit) | `where` filters rows |

Each folder has a `.yml` file with a description and ID tests. A **test** passes or fails; a **quality model** lists problem records to follow up.

### `tests/` (singular tests: return bad rows)
| File | Checks |
|---|---|
| `assert_sale_price_not_negative.sql` | No missing or negative price |
| `assert_revenue_matches_between_facts.sql` | Earned revenue is the same by order and by item |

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
| test | A rule the data must follow; fails if rows break it |
| dev / prod | Practice area / trusted version |

## 5. Commands
| Command | Does |
|---|---|
| `uv run dbt debug` | Checks setup and connection |
| `uv run dbt parse` | Checks the project can be read |
| `uv run dbt run --select NAME` | Builds models |
| `uv run dbt test --select NAME` | Runs tests |
| `uv run dbt build` | Builds and tests in dependency order |
| `git add`, `git commit`, `git push` | Choose, save, upload |

## 6. Tracing a failed test
FAIL line -> "compiled code at" file -> run that query in BigQuery -> find the cause -> fix -> rerun.

## 7. Things that confused me
- **Why no rows shown for a view?** A view stores only the query. Query it to see rows.
- **Why is `with` written once?** It opens the list of CTEs; commas add more.
- **U and M in VS Code?** Git: untracked (new) and modified.
- **Why is there no code in my tab?** The editor can show an old copy. A dot means unsaved.
- **Why nothing on GitHub?** Commits are local; there is no remote yet.
