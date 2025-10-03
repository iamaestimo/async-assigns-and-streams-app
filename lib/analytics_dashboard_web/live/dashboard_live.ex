defmodule AnalyticsDashboardWeb.DashboardLive do
  use AnalyticsDashboardWeb, :live_view
  require Logger

  @impl true
  def mount(_params, _session, socket) do
    # Start the metrics timer
    if connected?(socket) do
      :timer.send_interval(1000, self(), :tick)
    end

    # Generate initial data synchronously
    socket =
      socket
      |> assign(:metrics, generate_metrics())
      |> assign(:report, generate_report())
      |> assign(:page_title, "Analytics Dashboard")

    {:ok, socket}
  end

  @impl true
  def handle_info(:tick, socket) do
    # Generate new metrics every second
    new_metrics = generate_metrics()
    socket = assign(socket, :metrics, new_metrics)
    {:noreply, socket}
  end

  @impl true
  def handle_event("refresh_report", _params, socket) do
    # Generate report synchronously (blocks the UI)
    new_report = generate_report()
    socket = assign(socket, :report, new_report)
    {:noreply, socket}
  end

  # Generate mock metrics data
  defp generate_metrics do
    [
      %{name: "CPU Usage", value: :rand.uniform(100), unit: "%"},
      %{name: "Memory Usage", value: :rand.uniform(100), unit: "%"},
      %{name: "Active Users", value: :rand.uniform(1000), unit: "count"},
      %{name: "Requests/sec", value: :rand.uniform(500), unit: "req/s"}
    ]
  end

  # Generate a mock report (simulating a heavy operation)
  defp generate_report do
    # Simulate a heavy operation with a delay
    :timer.sleep(5000)

    %{
      title: "Daily Analytics Report",
      generated_at: DateTime.utc_now(),
      data: [
        %{metric: "Page Views", value: :rand.uniform(10000), change: "+#{:rand.uniform(20)}%"},
        %{metric: "Bounce Rate", value: "#{:rand.uniform(50)}%", change: "-#{:rand.uniform(5)}%"},
        %{metric: "Session Duration", value: "#{:rand.uniform(300)}s", change: "+#{:rand.uniform(30)}s"},
        %{metric: "Conversion Rate", value: "#{:rand.uniform(5)}%", change: "+#{:rand.uniform(2)}%"}
      ]
    }
  end
end
