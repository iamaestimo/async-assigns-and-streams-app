defmodule AnalyticsDashboard.Repo.Migrations.CreateJobListings do
  use Ecto.Migration

  def change do
    create table(:job_listings, primary_key: false) do
      add :id, :string, primary_key: true
      add :title, :string, null: false
      add :company_name, :string
      add :category_label, :string
      add :category_tag, :string
      add :country, :string
      add :location_display, :string
      add :location_area, :string
      add :latitude, :decimal
      add :longitude, :decimal
      add :contract_type, :string
      add :contract_time, :string
      add :salary_min, :integer
      add :salary_max, :integer
      add :salary_mid, :integer

      timestamps()
    end

    create index(:job_listings, [:category_tag])
    create index(:job_listings, [:country])
    create index(:job_listings, [:location_area])
    create index(:job_listings, [:contract_type])
  end
end
