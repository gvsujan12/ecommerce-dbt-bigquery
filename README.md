# E-commerce Analytics (dbt + BigQuery)

Revenue and customer-health analytics for TheLook, a fictional online clothing store, built with
dbt on BigQuery from the public dataset `bigquery-public-data.thelook_ecommerce`.

**Questions it answers**
- How much revenue is earned, and how much is only pending?
- Which customers are active, at risk, lapsed, or have never bought a kept order?
- Which traffic sources bring customers who buy and stay?
- Which open orders look stuck?

## Architecture

```
raw tables -> staging -> intermediate -> marts
              (views)     (views)         (tables)
```

| Layer | Models | Job |
|---|---|---|
| Staging | `stg_thelook__users`, `__orders`, `__order_items`, `__products` | One model per raw table: pick and rename columns |
| Intermediate | `int_order_items__grouped_by_order`, `int_orders__grouped_by_customer` | Add up items per order and orders per customer |
| Marts / core | `fct_orders`, `fct_order_items`, `dim_customers` | Facts and a customer dimension |
| Marts / customer | `customer_health_by_traffic_source` | Channel comparison |
| Marts / quality | `quality_stale_open_orders` | Orders to follow up |

Other pieces: a seed (`item_status_groups`), a macro (`days_since`), the `dbt_utils` package,
variables in `dbt_project.yml`, and singular and generic tests.

## Business rules and decisions
- **Earned revenue** is the sale price of `Complete` items. **Pending revenue** is `Shipped` and
  `Processing` items. `Cancelled` and `Returned` items count as neither. The rule lives in
  `seeds/item_status_groups.csv`: change one line to change it. The data has no payment method, so
  earned and pending are kept separate rather than merged into one number.
- **Cancelled and returned orders are kept** as customer behaviour (counts and rates) but add no revenue.
- **Customer status** uses the last kept order: active (up to 90 days), at risk (91 to 180), lapsed
  (over 180). A customer whose orders were all cancelled or returned is `no_kept_orders`, not
  `never_ordered`. Thresholds are variables in `dbt_project.yml` and are assumptions.
- **Personal data minimised:** street address, postcode and coordinates are not carried forward.

## Findings (figures change as the public dataset refreshes)
- Pending revenue is roughly twice earned revenue.
- About 92% of pending revenue sits in orders still `Shipped` or `Processing` more than 30 days
  after being placed, so pending should not be read as money about to arrive. This may be a quirk of
  the demo data.
- Buying, cancellation and return rates are almost identical across traffic sources.

## Testing and quality
Data tests cover keys, relationships, accepted values and price range. Two checks compare revenue
calculated by order and by item. SQLFluff enforces style. Every model and column is described;
browse them with `dbt docs`.

## Environments
`dev` builds into `dbt_dev`, `prod` into `dbt_prod`, in the same BigQuery project. Both are defined
in `~/.dbt/profiles.yml` (not in the repository).

## CI
GitHub Actions (`.github/workflows/ci.yml`) installs dependencies, runs `dbt parse` and lints the
SQL on every push and pull request. It uses a placeholder profile with no credentials, so it never
queries BigQuery and does not run the data tests. Run the full build locally.

## How to run
Requires Python 3.12, [uv](https://docs.astral.sh/uv/), and a Google Cloud project with BigQuery.

```bash
uv sync
gcloud auth application-default login      # oauth login used by the profile
# add an `ecommerce_dbt` profile to ~/.dbt/profiles.yml (see ci/profiles.yml for the shape;
# set your own project and dataset, method: oauth)
uv run dbt deps
uv run dbt seed
uv run dbt build                  # models and tests, into dev
uv run dbt build --target prod    # same, into prod
uv run dbt docs generate && uv run dbt docs serve
uv run sqlfluff lint models tests
```

## Limitations
- **Incremental models and snapshots are designed but not run.** The BigQuery project is on the
  free sandbox, which blocks `MERGE` and other DML. An incremental model's first build worked and
  later runs failed, so none is included in `models/`. The designs are in `examples/`; the snapshot
  example is untested.
- **CI does not run data tests** (no credentials, by design).
- Status thresholds (90, 180, 30 days) and the revenue grouping are assumptions to confirm with the business.
- The source dataset is regenerated periodically, so exact figures change between runs.
