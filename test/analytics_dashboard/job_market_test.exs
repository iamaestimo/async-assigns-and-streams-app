defmodule AnalyticsDashboard.JobMarketTest do
  use AnalyticsDashboard.DataCase

  alias AnalyticsDashboard.JobMarket
  alias AnalyticsDashboard.JobMarket.JobListing
  alias AnalyticsDashboard.Repo

  @csv_header "id,title,company_name,category_label,category_tag,country,location_display,location_area,latitude,longitude,contract_type,contract_time,salary_min,salary_max,salary_mid"

  describe "import_job_listings_from_csv/2" do
    test "imports listings and upserts existing records" do
      csv =
        build_csv([
          "001,Platform Engineer,Acme Corp,Engineering,engineering,United States,New York,New York,,,Permanent,Full-time,90000,120000,105000",
          "002,Data Analyst,Globex Corp,Analytics,analytics,Canada,Toronto,Toronto,,,Contract,Part-time,60000,80000,70000"
        ])

      path = write_csv!(csv)

      assert {:ok, %{inserted: 2}} = JobMarket.import_job_listings_from_csv(path)

      assert Repo.get(JobListing, "001").title == "Platform Engineer"
      assert Repo.get(JobListing, "002").country == "Canada"

      csv_update =
        build_csv([
          "001,Platform Engineer,Acme Corp,Engineering,engineering,United States,New York,New York,,,Permanent,Full-time,95000,125000,110000"
        ])

      update_path = write_csv!(csv_update)

      assert {:ok, %{inserted: 1}} = JobMarket.import_job_listings_from_csv(update_path)
      assert Repo.get(JobListing, "001").salary_min == 95_000
    end

    test "returns failures when rows are invalid" do
      csv =
        build_csv([
          "001,,Acme Corp,Engineering,engineering,United States,New York,New York,,,Permanent,Full-time,90000,120000,105000"
        ])

      path = write_csv!(csv)

      assert {:error, :invalid_rows, [%{row: %{id: "001"}} | _]} =
               JobMarket.import_job_listings_from_csv(path)
    end
  end

  describe "paginate_job_listings/1" do
    setup do
      insert_listing!("001",
        title: "Platform Engineer",
        company_name: "Acme",
        category_tag: "engineering"
      )

      insert_listing!("002",
        title: "Data Analyst",
        company_name: "Globex",
        category_tag: "analytics"
      )

      insert_listing!("003",
        title: "Product Manager",
        company_name: "Initech",
        category_tag: "product"
      )

      :ok
    end

    test "paginates and filters search results" do
      %{entries: entries, meta: meta} =
        JobMarket.paginate_job_listings(page: 1, per_page: 2, search: "Data")

      assert [%JobListing{title: "Data Analyst"}] = entries
      assert meta.total_entries == 1
    end

    test "applies attribute filters" do
      %{entries: entries} =
        JobMarket.paginate_job_listings(filters: %{category_tag: "engineering"})

      assert Enum.all?(entries, &(&1.category_tag == "engineering"))
    end
  end

  describe "available_filters/0" do
    setup do
      insert_listing!("010",
        title: "QA Engineer",
        company_name: "Acme",
        category_tag: "quality",
        country: "United States",
        contract_type: "Permanent",
        location_area: "Remote"
      )

      :ok
    end

    test "returns distinct filter values" do
      filters = JobMarket.available_filters()

      assert "quality" in filters[:category_tag]
      assert "United States" in filters[:country]
      assert "Permanent" in filters[:contract_type]
      assert "Remote" in filters[:location_area]
    end
  end

  defp build_csv(rows) do
    Enum.join([@csv_header | rows], "\n")
  end

  defp write_csv!(contents) do
    path = Path.join(System.tmp_dir!(), "job_market_#{System.unique_integer([:positive])}.csv")
    File.write!(path, contents)
    path
  end

  defp insert_listing!(id, attrs) do
    params =
      %{
        id: id,
        title: "Sample Job",
        company_name: "Company",
        category_label: "Category",
        category_tag: "category",
        country: "United States",
        location_display: "New York",
        location_area: "New York",
        latitude: nil,
        longitude: nil,
        contract_type: "Permanent",
        contract_time: "Full-time",
        salary_min: 80_000,
        salary_max: 100_000,
        salary_mid: 90_000
      }
      |> Map.merge(Enum.into(attrs, %{}))

    %JobListing{}
    |> JobListing.changeset(params)
    |> Repo.insert!()
  end
end
