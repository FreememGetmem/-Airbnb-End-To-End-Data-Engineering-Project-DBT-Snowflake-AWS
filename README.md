# Airbnb End-to-End dbt, Snowflake, and AWS Project

This repository is an exploratory data engineering project that transforms Airbnb-style
hosts, listings, and bookings data with dbt and Snowflake. The checked-in CSV files
provide 5,000 bookings, 200 hosts, and 500 listings (header excluded). Snowflake
staging objects are the dbt source, while the dbt project builds bronze, silver, and
gold models. AWS/S3 is represented in the SQL resource template, but this repository
does not contain a deployable AWS pipeline or orchestration code.

## Contents

- [Architecture](#architecture)
- [Repository structure](#repository-structure)
- [Data and source-to-target flow](#data-and-source-to-target-flow)
- [Snowflake setup](#snowflake-setup)
- [AWS/S3 ingestion template](#awss3-ingestion-template)
- [Local project setup](#local-project-setup)
- [Running dbt](#running-dbt)
- [dbt project details](#dbt-project-details)
- [Data model reference](#data-model-reference)
- [Generated and local-only artifacts](#generated-and-local-only-artifacts)
- [Known limitations and conventions](#known-limitations-and-conventions)

## Architecture

```text {"cellId":"text_ug5pf"}
SourceData/*.csv
      |
      | Load/upload to Snowflake (outside dbt, or via an S3 stage)
      v
AIRBNB.STAGING.{HOSTS, LISTINGS, BOOKINGS}
      |
      v
dbt bronze models (incremental tables)
      |
      v
dbt silver models (incremental tables and transformations)
      |
      v
dbt gold OBT / fact models
      |
      v
dbt snapshots (SCD Type 2-style dimension history)

```

The intended environment is:

- **Snowflake** for storage and SQL transformation.
- **dbt Core** for source declarations, model dependencies, incremental loads,
   snapshots, macros, analyses, and tests.
- **AWS S3** as an optional external staging location, using the template in
   `DDL/resources.sql`.
- **Python/uv** for the repository package environment and dbt dependencies.

No automated scheduler, CI/CD workflow, ingestion application, or AWS
infrastructure-as-code is included in the checked-in repository.

## Repository structure

```text {"cellId":"text_q9gpkj"}
.
├── README.md                         # Repository documentation
├── pyproject.toml                    # Python project and dbt dependencies
├── uv.lock                           # Locked Python environment
├── DDL/
│   ├── ddl.sql                       # Snowflake source-table definitions
│   ├── resources.sql                 # CSV file-format, S3 stage, COPY template
│   └── don'treadme.md                # Placeholder/empty file
├── SourceData/
│   ├── bookings.csv                  # 5,000 booking rows
│   ├── hosts.csv                     # 200 host rows
│   ├── listings.csv                  # 500 listing rows
│   └── don'treadme.md                # Placeholder/empty file
├── aws_dbt_snowflake_project/
│   ├── dbt_project.yml               # Project paths and model materialization rules
│   ├── profiles.yml                  # Environment-variable-based Snowflake profile
│   ├── README.md                     # dbt starter README (not repository-level docs)
│   ├── analyses/                     # Ad hoc dbt SQL exercises
│   ├── macros/                       # Reusable dbt/Jinja SQL macros
│   ├── models/
│   │   ├── sources/sources.yml       # AIRBNB.STAGING source declaration
│   │   ├── bronze/                   # Source pass-through/incremental tables
│   │   ├── silver/                   # Cleaned/enriched tables
│   │   └── gold/                     # OBT/fact and ephemeral models
│   ├── snapshots/                    # Host/listing/booking dimension snapshots
│   ├── tests/source_test.sql         # Warn-level source data test
│   ├── logs/                         # dbt execution logs
│   └── target/                       # dbt-generated compiled/run artifacts
├── logs/                             # Additional dbt logs
└── src/airbnb_e2e_dbt_snwoflake_aws/
    └── __init__.py                   # Package entry point

```

Directories such as `.venv/`, `target/`, `logs/`, and the Python package cache are
local/generated and should not normally be edited as source.

## Data and source-to-target flow

### Source staging

The dbt source definitions in `models/sources/sources.yml` expect these objects:

- Database: `AIRBNB`
- Schema: `STAGING`
- Tables: `HOSTS`, `LISTINGS`, and `BOOKINGS`

The names are lower-case in source YAML but Snowflake resolves unquoted identifiers
case-insensitively. `ddl.sql` creates tables with `HOSTS`, `LISTINGS`, and `BOOKINGS`
names in the active database/schema.

### Bronze

Bronze models read directly from staging and are configured as incremental tables:

- `bronze_hosts`
- `bronze_listings`
- `bronze_bookings`

For initial runs, dbt builds the table from the full source. On subsequent runs,
the model filters to rows whose `CREATED_AT` is newer than the maximum
`CREATED_AT` already in the bronze table. `unique_key` is configured for incremental
merge behavior.

### Silver

- `silver_hosts` replaces spaces in `HOST_NAME` with underscores and adds
   `RESPONSE_RATE_QUALITY` bands (Very Good, Good, Fair, Poor).
- `silver_listings` passes listing attributes through and derives
   `PRICE_PER_NIGHT_TAG` using the `tag` macro (Low, Medium, High).
- `silver_bookings` derives `TOTAL_BOOKING_AMOUNT` with the `multiply` macro.

Silver is configured as tables in the dbt project. The silver hosts and bookings
models are incremental with unique keys; silver listings is not currently
incremental.

### Gold

- `obt.sql` combines silver bookings, listings, and hosts into a denormalized
   one-big-table (OBT) using the fully qualified `AIRBNB.SILVER` tables.
- `fact.sql` selects business fields from `AIRBNB.GOLD.OBT` and joins
   configured snapshot/dimension relations.
- `models/gold/ephemeral/` contains ephemeral hosts, listings, and bookings
   projections selected from OBT or fact inputs.

Because the fact and snapshot definitions use explicit/variable Snowflake names,
schema naming and database availability must match the deployed environment.

### Snapshots

The snapshot definitions describe:

- `dim_hosts`
- `dim_listings`
- `dim_bookings`

They use timestamp-based change detection and unique keys. Their YAML `relation`
entries reference dbt models, and `dbt_valid_to_current` is set to
`to_date('9999-12-31')`. Validate these snapshots in the installed dbt version
before production use; snapshot YAML syntax and referenced model names should be
compatible with the project.

## Snowflake setup

### 1. Create/configure the database

Run `DDL/ddl.sql` in the intended database and schema to create source tables.
Before running it, confirm which database/schema is active or qualify the table
names explicitly. `CREATE OR REPLACE TABLE` will replace the listed tables.

The source tables are:

| Table | Primary key | Main fields |
| --- | --- | --- |
| `HOSTS` | `HOST_ID` | host name, host since date, superhost flag, response rate |
| `LISTINGS` | `LISTING_ID` | host/property/room attributes, capacity, location, price |
| `BOOKINGS` | `BOOKING_ID` | listing, date, nights, fees, amount, status |

Staging CSV loading is not automated by dbt in this repository. Load the CSV files
into `AIRBNB.STAGING.HOSTS`, `AIRBNB.STAGING.LISTINGS`, and
`AIRBNB.STAGING.BOOKINGS` using Snowflake worksheets, Snowsight, SnowSQL, a stage,
or another existing ingestion process.

### 2. Configure dbt credentials

`aws_dbt_snowflake_project/profiles.yml` reads these environment variables:

| Variable | Profile setting |
| --- | --- |
| `DBT_ACCOUNT` | Snowflake account |
| `DBT_USER` | Snowflake login |
| `DBT_PASSWORD` | Snowflake password |
| `DBT_ROLE` | Snowflake role |
| `DBT_DATABASE` | Default database |
| `DBT_WAREHOUSE` | Compute warehouse |
| `DBT_SCHEMA` | Default schema |

PowerShell example:

```powershell {"cellId":"powershell_lkg0bi"}
$env:DBT_ACCOUNT = "<account>"
$env:DBT_USER = "<user>"
$env:DBT_PASSWORD = "<password>"
$env:DBT_ROLE = "<role>"
$env:DBT_DATABASE = "AIRBNB"
$env:DBT_WAREHOUSE = "<warehouse>"
$env:DBT_SCHEMA = "<working_schema>"

```

Do not commit real credentials. The repository `.gitignore` excludes `.env`, but
this profile currently requires environment variables to be exported; it does not
automatically load a `.env` file.

## AWS/S3 ingestion template

`DDL/resources.sql` is a starting template for an S3-backed Snowflake stage:

1. Creates `csv_format`.
2. Creates/replaces a stage named `snowstage`.
3. Shows a `COPY INTO` pattern from S3.

It contains placeholder URL, table name, file name, AWS key, and AWS secret values.
Replace placeholders and choose a secure credential mechanism appropriate for the
target environment. AWS access keys embedded directly in SQL or source control are
not recommended. Prefer managed/external stage credentials supported by the team's
Snowflake/AWS architecture.

This file is a template, not an end-to-end AWS setup: no S3 bucket provisioning,
IAM policy, Snowflake storage integration, KMS configuration, or scheduled load is
provided.

## Local project setup

Requirements:

- Python 3.11 or newer.
- [uv](https://docs.astral.sh/uv/) or another Python environment manager.
- Access to a Snowflake account, role, warehouse, and database.
- dbt Core and the Snowflake adapter.

From the repository root:

```powershell {"cellId":"powershell_cj8jk"}
uv sync

```

The dependencies declared in `pyproject.toml` are `dbt-core>=1.12.8` and
`dbt-snowflake>=1.12.6`. `uv.lock` provides the reproducible resolved environment.

The project package also defines an `airbnb-e2e-dbt-snwoflake-aws` console script,
which calls `main()` in `src/airbnb_e2e_dbt_snwoflake_aws/__init__.py`.

## Running dbt

Run dbt from the dbt project directory:

```powershell {"cellId":"powershell_nymcz"}
cd aws_dbt_snowflake_project
dbt debug
dbt deps
dbt compile
dbt snapshot
dbt run
dbt test

```

To run only part of the graph:

```powershell {"cellId":"powershell_b00pr"}
dbt run --select bronze
dbt run --select silver
dbt run --select gold
dbt test --select source:staging
dbt docs generate
dbt docs serve

```

Exact selectors and snapshot behavior depend on the resolved dbt graph, references,
and project syntax. Use `dbt ls` to inspect discovered resources in the target
environment.

## dbt project details

### Materializations and schemas

`dbt_project.yml` assigns:

- bronze models: table, `BRONZE` schema;
- silver models: table, `SILVER` schema;
- gold models: table, `GOLD` schema;
- gold ephemeral models: ephemeral.

The project name and profile name are both `aws_dbt_snowflake_project`.

### Macros

| Macro | Purpose |
| --- | --- |
| `multiply(x, y, precision)` | Returns rounded `x * y`. |
| `tag(colname)` | Maps values below 100/200 to Low/Medium/High. |
| `trimmer(colname)` | Trims leading/trailing characters or spaces; inspect macro for exact behavior. |
| `generate_schema_name(custom_schema_name, node)` | Custom schema-name override used by dbt. |

Macro SQL should be reviewed before relying on it because custom naming behavior
can differ from dbt's default schema generation.

### Tests

`tests/source_test.sql` is a custom warn-level test that returns source bookings
with `BOOKING_AMOUNT < 200`. Any returned rows produce a warning rather than a
hard failure. This test is designed as an example and should not be interpreted as
data quality coverage for the whole project.

dbt also discovers the normal test resources in `target/compiled` if generated,
but no comprehensive schema/column tests are checked in under a top-level
`schema.yml` at present.

### Analyses

`analyses/` contains SQL exercises for exploration, conditional logic, loops, and
playing/experimentation. Analyses are not run in normal `dbt run` or `dbt test`
execution.

## Data model reference

### Hosts CSV

`hosts.csv` columns:

`HOST_ID`, `HOST_NAME`, `HOST_SINCE`, `IS_SUPERHOST`, `RESPONSE_RATE`,
`CREATED_AT`.

### Listings CSV

`listings.csv` columns:

`LISTING_ID`, `HOST_ID`, `PROPERTY_TYPE`, `ROOM_TYPE`, `CITY`, `COUNTRY`,
`ACCOMMODATES`, `BEDROOMS`, `BATHROOMS`, `PRICE_PER_NIGHT`, `CREATED_AT`.

### Bookings CSV

`bookings.csv` columns:

`BOOKING_ID`, `LISTING_ID`, `BOOKING_DATE`, `NIGHTS_BOOKED`,
`BOOKING_AMOUNT`, `CLEANING_FEE`, `SERVICE_FEES`/`SERVICE_FEE`,
`BOOKING_STATUS`, `CREATED_AT`.

The CSV header uses `service_fee`; it also appears with a trailing `S` in the
written description above only to make the fee naming ambiguity explicit. The
source DDL declares `SERVICE_FEE`. Confirm that no loader renames or adds this
column.

## Generated and local-only artifacts

- `target/` contains dbt compiled SQL, manifests, run results, graph data, and
   dbt LSP artifacts. It is generated output and can be stale.
- `logs/` contains execution logs and should not be treated as source.
- `.venv/` is a local virtual environment and is ignored.
- `.env` is ignored, and credentials should remain outside Git.

Before sharing or debugging, regenerate `target/` and inspect logs from the
current environment rather than assuming checked-in artifacts are current.

## Known limitations and conventions

- AWS/S3 resources are templates/placeholders; an end-to-end AWS pipeline is not
   implemented.
- Source CSV loading and orchestration are manual/not included.
- Credential and Snowflake account-specific values are environment-dependent.
- The project name contains `snwoflake` (misspelled) and is retained for
   compatibility; renaming would affect package and project identifiers.
- Several gold/snapshot models use fully qualified or hard-coded `AIRBNB` names,
   so they require that database and the expected schemas to exist.
- Ephemeral and snapshot references should be validated in `dbt compile`/
   `dbt ls`; the repository's current generated artifacts may not represent the
   latest source changes.
- Incremental bronze/silver logic relies on `CREATED_AT` and should be checked
   against source timestamp/type conventions.
- The fact model and snapshot configuration need graph-level validation before
   assuming they compile and run together.
- The custom test is informational/warn-only rather than a production data quality
   contract.

If a user has project access, the safest onboarding sequence is: review and
create source objects, load or stage CSV data, export profile variables, run
`dbt debug`, inspect the graph with `dbt ls`, and only then run/ test selected
dbt resources.
