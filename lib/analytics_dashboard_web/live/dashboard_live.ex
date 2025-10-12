defmodule AnalyticsDashboardWeb.DashboardLive do
  use AnalyticsDashboardWeb, :live_view

  alias AnalyticsDashboard.JobMarket
  alias Phoenix.LiveView.AsyncResult

  @per_page_options [25, 50, 100]
  @filter_params ~w(category_tag country contract_type location_area)

  @impl true
  def mount(_params, _session, socket) do
    socket =
      socket
      |> assign(:page_title, "Job Market Overview")
      |> assign(:page, 1)
      |> assign(:per_page, hd(@per_page_options))
      |> assign(:search, "")
      |> assign(:filters, %{})
      |> assign(:filter_options, JobMarket.available_filters())
      |> assign(:job_listing_data, AsyncResult.loading())
      |> assign(:job_listing_meta, %{page: 1, per_page: hd(@per_page_options), total_entries: 0})
      |> stream(:job_listings, [])
      |> assign_async(:trending_jobs, fn ->
        # {:ok, %{trending_jobs: JobMarket.get_trending_jobs(limit: 5)}}

        # Record start time
        start_time = System.monotonic_time(:millisecond)

        result = JobMarket.get_trending_jobs(limit: 20)

        # Calculate duration
        duration = System.monotonic_time(:millisecond) - start_time

        # Track in AppSignal
        Appsignal.add_distribution_value("trending_jobs.load_time", duration)
        Appsignal.increment_counter("trending_jobs.loaded")

        {:ok, %{trending_jobs: result}}
      end)

    socket =
      if connected?(socket) do
        load_job_listings(socket)
      else
        socket
      end

    {:ok, socket}
  end

  @impl true
  def handle_event("search", %{"q" => query}, socket) do
    socket =
      socket
      |> assign(:search, String.trim(query))
      |> assign(:page, 1)
      |> load_job_listings()

    {:noreply, socket}
  end

  @impl true
  def handle_event("filter", params, socket) do
    filters =
      params
      |> Map.take(@filter_params)
      |> Enum.reduce(%{}, fn
        {key, ""}, acc -> Map.delete(acc, String.to_existing_atom(key))
        {key, value}, acc -> Map.put(acc, String.to_existing_atom(key), value)
      end)

    socket =
      socket
      |> assign(:filters, filters)
      |> assign(:page, 1)
      |> load_job_listings()

    {:noreply, socket}
  end

  @impl true
  def handle_event("change_per_page", %{"per_page" => per_page}, socket) do
    per_page = parse_positive_integer(per_page, socket.assigns.per_page)

    socket =
      socket
      |> assign(:per_page, per_page)
      |> assign(:page, 1)
      |> load_job_listings()

    {:noreply, socket}
  end

  @impl true
  def handle_event("paginate", %{"page" => page}, socket) do
    page_number = parse_positive_integer(page, socket.assigns.page)

    socket =
      socket
      |> assign(:page, page_number)
      |> load_job_listings()

    {:noreply, socket}
  end

  @impl true
  def handle_event("reset_filters", _params, socket) do
    socket =
      socket
      |> assign(:filters, %{})
      |> assign(:page, 1)
      |> load_job_listings()

    {:noreply, socket}
  end

  @impl true
  def handle_event("reload_job_listings", _params, socket) do
    {:noreply, load_job_listings(socket)}
  end

  @impl true
  def handle_async(:job_listing_data, {:ok, page}, socket) do
    %{entries: entries, meta: meta} = page

    socket =
      socket
      |> assign(:job_listing_data, AsyncResult.ok(socket.assigns.job_listing_data, page))
      |> assign(:job_listing_meta, meta)
      |> stream(:job_listings, entries, reset: true)

    {:noreply, socket}
  end

  @impl true
  def handle_async(:job_listing_data, {:exit, reason}, socket) do
    socket =
      assign(
        socket,
        :job_listing_data,
        AsyncResult.failed(socket.assigns.job_listing_data, reason)
      )

    {:noreply, socket}
  end

  defp load_job_listings(socket) do
    params = [
      page: socket.assigns.page,
      per_page: socket.assigns.per_page,
      search: socket.assigns.search,
      filters: socket.assigns.filters
    ]

    socket
    |> assign(:job_listing_data, AsyncResult.loading(socket.assigns.job_listing_data))
    |> start_async(:job_listing_data, fn -> JobMarket.paginate_job_listings(params) end)
  end

  defp parse_positive_integer(value, fallback) when is_binary(value) do
    case Integer.parse(value) do
      {int, _} when int > 0 -> int
      _ -> fallback
    end
  end

  defp parse_positive_integer(value, _fallback) when is_integer(value) and value > 0, do: value
  defp parse_positive_integer(_value, fallback), do: fallback

  defp per_page_options, do: @per_page_options

  defp filter_selected?(filters, key, value), do: Map.get(filters, key) == value

  defp previous_page?(%{page: page}), do: page > 1

  defp next_page?(%{page: page, per_page: per_page, total_entries: total}) do
    page * per_page < total
  end

  defp page_bounds(%{page: page, per_page: per_page, total_entries: total}) when total > 0 do
    first = (page - 1) * per_page + 1
    last = min(page * per_page, total)
    {first, last}
  end

  defp page_bounds(_meta), do: {0, 0}

  defp salary_band(%{salary_min: min, salary_max: max})
       when is_integer(min) and is_integer(max) do
    "#{format_currency(min)} – #{format_currency(max)}"
  end

  defp salary_band(%{salary_mid: mid}) when is_integer(mid), do: format_currency(mid)
  defp salary_band(_job), do: "n/a"

  defp format_currency(value) when is_integer(value) do
    "$" <> format_number(value)
  end

  defp format_currency(_), do: "n/a"

  defp format_number(value) do
    value
    |> Integer.to_string()
    |> String.reverse()
    |> String.replace(~r/.{3}(?=.)/, "\\0,")
    |> String.reverse()
  end

  defp location_label(job) do
    job.location_display || job.location_area || job.country || "Remote"
  end

  defp async_error_message({:exit, reason}), do: inspect(reason)
  defp async_error_message({:error, reason}), do: inspect(reason)
  defp async_error_message(reason), do: inspect(reason)
end
