#
defmodule TransitSystem.Repo.Migrations.CreateRoutes do
  use Ecto.Migration

  def change do
    create table(:routes, primary_key: false) do
      add :route_id, :bigint, primary_key: true
      add :feed_version_id, references(:feed_versions, on_delete: :delete_all), null: false
      add :agency_id, :string
      add :route_short_name, :string
      add :route_long_name, :string
      add :route_type, :integer
      add :transport_type, :string
      add :circular, :boolean
      add :urban, :boolean
      add :night, :boolean

      timestamps()
    end

    create index(:routes, [:feed_version_id])
  end
end
