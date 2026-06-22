defmodule TransitSystem.Repo.Migrations.AddStopTimesCompositeIndex do
  use Ecto.Migration

  def change do
    create index(:stop_times, [:trip_id, :stop_sequence])
  end
end
