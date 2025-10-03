defmodule AnalyticsDashboardWeb.PageController do
  use AnalyticsDashboardWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
