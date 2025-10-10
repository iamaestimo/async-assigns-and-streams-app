defmodule AnalyticsDashboard.JobMarket do
  @moduledoc """
  Domain logic for importing and querying job market listings.
  """

  import Ecto.Query

  alias Decimal
  alias NimbleCSV.RFC4180, as: CSV
  alias AnalyticsDashboard.Repo
  alias AnalyticsDashboard.JobMarket.JobListing

  @csv_headers ~w(
    id
    title
    company_name
    category_label
    category_tag
    country
    location_display
    location_area
    latitude
    longitude
    contract_type
    contract_time
    salary_min
    salary_max
    salary_mid
  )a

  @csv_header_strings Enum.map(@csv_headers, &Atom.to_string/1)

  @decimal_fields [:latitude, :longitude]
  @integer_fields [:salary_min, :salary_max, :salary_mid]
  @filter_fields [:category_tag, :country, :contract_type, :location_area]

  @default_page 1
  @default_page_size 50
  @max_page_size 200

  @doc """
  Returns a paginated list of job listings.

  Options:

    * `:page` - the page number (1-indexed)
    * `:per_page` - the page size (defaults to #{@default_page_size})
    * `:search` - case-insensitive substring applied to title and company name
    * `:filters` - map of attribute filters (currently supports category_tag, country, contract_type)
    * `:order` - tuple `{field, direction}`
  """
  def paginate_job_listings(opts \\ []) do
    page = opts |> Keyword.get(:page, @default_page) |> normalize_page()
    per_page = opts |> Keyword.get(:per_page, @default_page_size) |> normalize_page_size()
    search = Keyword.get(opts, :search)
    filters = Keyword.get(opts, :filters, %{})
    order = Keyword.get(opts, :order, {:inserted_at, :desc})

    base_query =
      JobListing
      |> apply_search(search)
      |> apply_filters(filters)

    ordered_query = apply_order(base_query, order)

    total_entries = Repo.aggregate(base_query, :count, :id)

    entries =
      ordered_query
      |> limit(^per_page)
      |> offset(^(per_page * (page - 1)))
      |> Repo.all()

    %{entries: entries, meta: %{page: page, per_page: per_page, total_entries: total_entries}}
  end

  @doc """
  Lists all job listings with optional filters (non-paginated).
  """
  def list_job_listings(opts \\ []) do
    paginate_job_listings(opts)[:entries]
  end

  @doc """
  Returns distinct values for supported filter fields.
  """
  def available_filters(fields \\ @filter_fields) do
    fields
    |> Enum.filter(&(&1 in @filter_fields))
    |> Enum.reduce(%{}, fn field, acc ->
      Map.put(acc, field, distinct_values(field))
    end)
  end

  def distinct_values(field) when field in @filter_fields do
    JobListing
    |> where([j], not is_nil(field(j, ^field)) and field(j, ^field) != ^"")
    |> distinct(true)
    |> order_by([j], asc: field(j, ^field))
    |> select([j], field(j, ^field))
    |> Repo.all()
  end

  @doc """
  Returns trending job listings based on recency, salary, and category popularity.

  Options:
    * `:limit` - number of trending jobs to return (default: 5)
  """
  def get_trending_jobs(opts \\ []) do
    limit = Keyword.get(opts, :limit, 5)

    # Get jobs from the last 30 days, prioritize:
    # - Recent insertions
    # - Higher salaries
    # - Popular categories (Analytics, Engineering, Data Science)
    thirty_days_ago = DateTime.utc_now() |> DateTime.add(-30, :day)

    JobListing
    |> where([j], j.inserted_at >= ^thirty_days_ago)
    |> where([j], not is_nil(j.salary_mid) or not is_nil(j.salary_max))
    |> order_by([j], desc: j.inserted_at)
    |> order_by([j], desc: fragment("COALESCE(?, ?)", j.salary_max, j.salary_mid))
    |> limit(^limit)
    |> Repo.all()
  end

  @doc """
  Imports job listings from a CSV file.

  When `:truncate?` is true, all existing listings are removed before import.
  Returns `{:ok, %{inserted: count, skipped: skipped}}` on success or
  `{:error, :invalid_rows, failures}` when some rows fail validation.
  """
  def import_job_listings_from_csv(path, opts \\ []) when is_binary(path) do
    truncate? = Keyword.get(opts, :truncate?, false)

    Repo.transaction(fn ->
      if truncate?, do: Repo.delete_all(JobListing)

      {valid_rows, failures} =
        path
        |> csv_rows_stream()
        |> Enum.reduce({[], []}, &handle_row/2)

      case failures do
        [] ->
          inserted = upsert_rows(Enum.reverse(valid_rows))
          %{inserted: inserted, skipped: 0}

        _ ->
          Repo.rollback({:invalid_rows, Enum.reverse(failures)})
      end
    end)
    |> case do
      {:ok, result} -> {:ok, result}
      {:error, {:invalid_rows, failures}} -> {:error, :invalid_rows, failures}
      {:error, reason} -> {:error, reason}
    end
  end

  defp csv_rows_stream(path) do
    path
    |> File.stream!([], :line)
    |> CSV.parse_stream()
    |> Stream.reject(&header_row?/1)
    |> Stream.reject(&blank_row?/1)
  end

  defp handle_row(row, {valid_acc, error_acc}) do
    attrs = build_attrs(row)

    case JobListing.changeset(%JobListing{}, attrs) |> Ecto.Changeset.apply_action(:insert) do
      {:ok, listing} ->
        map = listing |> Map.from_struct() |> Map.drop([:__meta__])
        {[map | valid_acc], error_acc}

      {:error, changeset} ->
        errors = format_errors(changeset)
        {valid_acc, [%{row: attrs, errors: errors} | error_acc]}
    end
  end

  defp upsert_rows([]), do: 0

  defp upsert_rows(rows) do
    now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

    rows
    |> dedupe_rows()
    |> Enum.chunk_every(500)
    |> Enum.reduce(0, fn chunk, acc ->
      entries =
        Enum.map(chunk, fn attrs ->
          attrs
          |> Map.put(:inserted_at, now)
          |> Map.put(:updated_at, now)
        end)

      {count, _} =
        Repo.insert_all(JobListing, entries,
          on_conflict: {:replace_all_except, [:id, :inserted_at]},
          conflict_target: :id
        )

      acc + count
    end)
  end

  defp build_attrs(row) do
    @csv_headers
    |> Enum.zip(row)
    |> Enum.reduce(%{}, fn {field, value}, acc ->
      Map.put(acc, field, normalize(field, value))
    end)
  end

  defp normalize(_field, value) when value in [nil, ""], do: nil
  defp normalize(:id, value), do: String.trim(value)

  defp normalize(field, value) when field in @integer_fields do
    value
    |> String.trim()
    |> parse_integer()
  end

  defp normalize(field, value) when field in @decimal_fields do
    value
    |> String.trim()
    |> parse_decimal()
  end

  defp normalize(_field, value), do: String.trim(value)

  defp parse_integer(""), do: nil

  defp parse_integer(value) do
    case Integer.parse(value) do
      {int, _} -> int
      :error -> nil
    end
  end

  defp parse_decimal(""), do: nil

  defp parse_decimal(value) do
    case Decimal.parse(value) do
      {decimal, _rest} -> decimal
      :error -> nil
    end
  end

  defp apply_search(query, nil), do: query
  defp apply_search(query, ""), do: query

  defp apply_search(query, term) do
    pattern = "%" <> term <> "%"

    query
    |> where(
      [
        j
      ],
      ilike(j.title, ^pattern) or ilike(j.company_name, ^pattern)
    )
  end

  defp apply_filters(query, filters) when filters in [nil, %{}], do: query

  defp apply_filters(query, filters) do
    Enum.reduce(filters, query, fn
      {:category_tag, value}, acc when value not in [nil, ""] ->
        where(acc, [j], j.category_tag == ^value)

      {:country, value}, acc when value not in [nil, ""] ->
        where(acc, [j], j.country == ^value)

      {:contract_type, value}, acc when value not in [nil, ""] ->
        where(acc, [j], j.contract_type == ^value)

      {:location_area, value}, acc when value not in [nil, ""] ->
        where(acc, [j], j.location_area == ^value)

      _pair, acc ->
        acc
    end)
  end

  defp apply_order(query, {field, direction}) when direction in [:asc, :desc] do
    if field in JobListing.__schema__(:fields) do
      order_by(query, [j], [{^direction, field(j, ^field)}])
    else
      order_by(query, desc: :inserted_at)
    end
  end

  defp apply_order(query, _), do: order_by(query, desc: :inserted_at)

  defp normalize_page(page) when is_integer(page) and page > 0, do: page

  defp normalize_page(page) when is_binary(page) do
    case Integer.parse(page) do
      {int, _} when int > 0 -> int
      _ -> @default_page
    end
  end

  defp normalize_page(_), do: @default_page

  defp normalize_page_size(size) when is_integer(size) and size > 0 do
    min(size, @max_page_size)
  end

  defp normalize_page_size(size) when is_binary(size) do
    case Integer.parse(size) do
      {int, _} -> normalize_page_size(int)
      :error -> @default_page_size
    end
  end

  defp normalize_page_size(_), do: @default_page_size

  defp dedupe_rows(rows) do
    {deduped, _seen_ids} =
      Enum.reduce(rows, {[], MapSet.new()}, fn row, {acc, seen} ->
        if MapSet.member?(seen, row.id) do
          {acc, seen}
        else
          {[row | acc], MapSet.put(seen, row.id)}
        end
      end)

    Enum.reverse(deduped)
  end

  defp header_row?(row) do
    row
    |> Enum.map(&String.trim/1)
    |> Kernel.==(@csv_header_strings)
  end

  defp blank_row?(row) do
    Enum.all?(row, fn cell -> cell |> String.trim() == "" end)
  end

  defp format_errors(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {message, opts} ->
      Enum.reduce(opts, message, fn {key, value}, acc ->
        String.replace(acc, "%{#{key}}", to_string(value))
      end)
    end)
  end
end
