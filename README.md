# AnalyticsDashboard

To start your Phoenix server:

* Run `mix setup` to install and setup dependencies
* Start Phoenix endpoint with `mix phx.server` or inside IEx with `iex -S mix phx.server`

Now you can visit [`localhost:4000`](http://localhost:4000) from your browser.

Ready to run in production? Please [check our deployment guides](https://hexdocs.pm/phoenix/deployment.html).

## Job market dashboard

The root LiveView (`/`) now surfaces the imported job market dataset with:

* server-side pagination, filtering, and full-text search across titles and company names
* streaming table updates backed by `Phoenix.LiveView.AsyncResult` and LiveView streams
* filter pickers (category, country, contract type, location area) hydrated from the database

### Importing job listings from CSV

1. Ensure a PostgreSQL instance is available and `mix setup` has run to create/migrate the database.
2. Import the CSV using the provided mix task (ids must be unique):

       mix job_market.import path/to/job_listings.csv --truncate

   * `--truncate` (optional) clears existing data before inserting.
   * `--read-ahead` controls the chunk size used while streaming the CSV (defaults to `1024`).

3. Start the server with `mix phx.server` and explore the dashboard at [`/`](http://localhost:4000).

The importer upserts rows on the job id, so subsequent runs update existing records in-place.

### Database configuration

The project reads the following environment variables (with sensible defaults for local development):

* `POSTGRES_USER`, `POSTGRES_PASSWORD`, `POSTGRES_HOST`, `POSTGRES_DB`
* `DATABASE_URL` (production) and `DATABASE_SSL`

Check `config/dev.exs`, `config/test.exs`, and `config/runtime.exs` for the full configuration.

### Running tests

    mix test
