defmodule AnalyticsDashboard.Repo do
  use Ecto.Repo,
    otp_app: :analytics_dashboard,
    adapter: Ecto.Adapters.Postgres
end
