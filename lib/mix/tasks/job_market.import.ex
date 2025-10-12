defmodule Mix.Tasks.JobMarket.Import do
  @moduledoc """
  Imports job listings from a CSV file into the local database.

  ## Usage

      mix job_market.import path/to/job_listings.csv [--truncate] [--read-ahead SIZE]
  """

  use Mix.Task

  @shortdoc "Imports job listings from a CSV file"
  @requirements ["app.start"]

  @impl Mix.Task
  def run(args) do
    {opts, argv, _invalid} =
      OptionParser.parse(args,
        strict: [truncate: :boolean, read_ahead: :integer]
      )

    case argv do
      [path] -> do_import(path, opts)
      _ -> Mix.raise("Expected: mix job_market.import path/to/file.csv")
    end
  end

  defp do_import(path, opts) do
    options =
      opts
      |> Enum.into(%{})
      |> Map.take([:truncate, :read_ahead])
      |> Enum.map(fn
        {:truncate, true} -> {:truncate?, true}
        {:truncate, false} -> {:truncate?, false}
        {:read_ahead, value} -> {:read_ahead, value}
      end)

    case AnalyticsDashboard.JobMarket.import_job_listings_from_csv(path, options) do
      {:ok, %{inserted: inserted}} ->
        Mix.shell().info("Imported #{inserted} job listings from #{path}")

      {:error, :invalid_rows, failures} ->
        Mix.shell().error("Import failed — invalid rows encountered:")

        Enum.each(failures, fn %{row: row, errors: errors} ->
          Mix.shell().error("Row: #{inspect(row)}")
          Mix.shell().error("Errors: #{inspect(errors)}")
        end)

      {:error, reason} ->
        Mix.raise("Import failed: #{inspect(reason)}")
    end
  end
end
