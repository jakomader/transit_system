#
defmodule TransitSystem.Repo.Migrations.CreateTrips do
  use Ecto.Migration

  def change do
    create table(:trips, primary_key: false) do
      add :trip_id, :bigint, primary_key: true
      add :feed_version_id, references(:feed_versions, on_delete: :delete_all),
      null: false

      add :route_id,
        references(:routes, column: :route_id, type: :bigint, on_delete: :delete_all),
        null: false
      add :service_id, :bigint
      add :direction_id, :integer
      add :shape_id, :string

      timestamps()
    end

    create index(:trips, [:feed_version_id])
    create index(:trips, [:route_id])
    create index(:trips, [:shape_id])
  end
end
