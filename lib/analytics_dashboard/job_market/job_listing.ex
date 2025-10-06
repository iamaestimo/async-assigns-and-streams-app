defmodule AnalyticsDashboard.JobMarket.JobListing do
  @moduledoc """
  Schema for representing imported job market listings.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :string, []}
  schema "job_listings" do
    field(:title, :string)
    field(:company_name, :string)
    field(:category_label, :string)
    field(:category_tag, :string)
    field(:country, :string)
    field(:location_display, :string)
    field(:location_area, :string)
    field(:latitude, :decimal)
    field(:longitude, :decimal)
    field(:contract_type, :string)
    field(:contract_time, :string)
    field(:salary_min, :integer)
    field(:salary_max, :integer)
    field(:salary_mid, :integer)

    timestamps()
  end

  @cast_fields [
    :id,
    :title,
    :company_name,
    :category_label,
    :category_tag,
    :country,
    :location_display,
    :location_area,
    :latitude,
    :longitude,
    :contract_type,
    :contract_time,
    :salary_min,
    :salary_max,
    :salary_mid
  ]

  @doc false
  def changeset(job_listing, attrs) do
    job_listing
    |> cast(attrs, @cast_fields)
    |> validate_required([:id, :title])
    |> validate_number(:salary_min, greater_than_or_equal_to: 0)
    |> validate_number(:salary_max, greater_than_or_equal_to: 0)
    |> validate_salary_range()
  end

  defp validate_salary_range(changeset) do
    min = get_field(changeset, :salary_min)
    max = get_field(changeset, :salary_max)

    case {min, max} do
      {min, max} when is_integer(min) and is_integer(max) and max < min ->
        add_error(changeset, :salary_max, "must be greater than or equal to salary_min")

      _ ->
        changeset
    end
  end
end
