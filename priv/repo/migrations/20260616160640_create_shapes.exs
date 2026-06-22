#-
defmodule TransitSystem.Repo.Migrations.CreateShapes do
  use Ecto.Migration

  def change do
    create table(:shapes) do
      add :feed_version_id, references(:feed_versions, on_delete: :delete_all), null: false
      add :shape_id, :string, null: false
      add :shape_pt_lat, :float, null: false
      add :shape_pt_lon, :float, null: false
      add :shape_pt_sequence, :integer, null: false
      add :shape_dist_travelled, :float

      timestamps()
    end

    create index(:shapes, [:feed_version_id])
    create index(:shapes, [:shape_id, :shape_pt_sequence])
  end
end
