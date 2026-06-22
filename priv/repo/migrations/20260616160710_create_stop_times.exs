defmodule TransitSystem.Repo.Migrations.CreateStopTimes do
  use Ecto.Migration

  def change do
    create table(:stop_times) do
      add :feed_version_id, references(:feed_versions, on_delete: :delete_all), null: false

      add :trip_id, references(:trips, column: :trip_id, type: :bigint, on_delete: :delete_all),
        null: false

      add :stop_id, references(:stops, column: :stop_id, type: :bigint, on_delete: :delete_all),
        null: false

      add :arrival_time_sec, :integer, null: false
      add :departure_time_sec, :integer, null: false
      add :stop_sequence, :integer, null: false
      add :shape_id, :string
      add :shape_dist_traveled, :float

      timestamps()
    end

    create index(:stop_times, [:trip_id])
    create index(:stop_times, [:stop_id])
    create index(:stop_times, [:shape_id])
  end
end
