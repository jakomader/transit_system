#
defmodule TransitSystem.Repo.Migrations.CreateStops do
  use Ecto.Migration

  def change do
    create table(:stops, primary_key: false) do
      add :stop_id, :bigint, primary_key: true
      add :feed_version_id, references(:feed_versions, on_delete: :delete_all, ), null: false
      add :stop_code, :string
      add :stop_name, :string
      add :stop_lat, :float
      add :stop_lon, :float
      add :location_type, :integer
      add :wheelchair_boarding, :integer
      add :transport_type, :string

      timestamps()
    end

    create index(:stops, [:feed_version_id]) # Usage: updating db with 24-h delay, _version-archive extended.
    create index(:stops, [:stop_lat, :stop_lon]) # Usage: finding shortest paths with 1-2 legs
  end
end
