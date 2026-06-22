#
defmodule TransitSystem.Repo.Migrations.CreateFeedVersions do
  use Ecto.Migration

  def change do
    create table(:feed_versions) do
      add :version, :string, null: false
      add :feed_date, :date, null: false
      add :file_path, :string, null: false
      add :is_active, :boolean, default: false, null: false

      timestamps()
    end
  end
end
