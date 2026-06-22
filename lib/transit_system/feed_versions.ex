defmodule TransitSystem.FeedVersion do
  use Ecto.Schema
  import Ecto.Changeset

  schema "feed_versions" do
    field :version, :string
    field :feed_date, :date
    field :file_path, :string
    field :is_active, :boolean, default: false

    has_many :routes, TransitSystem.Route, foreign_key: :feed_version_id
    has_many :trips, TransitSystem.Trip, foreign_key: :feed_version_id
    has_many :stops, TransitSystem.Stop, foreign_key: :feed_version_id
    has_many :shapes, TransitSystem.Shape, foreign_key: :feed_version_id
    has_many :stop_times, TransitSystem.StopTime, foreign_key: :feed_version_id

    timestamps()
  end

  def changeset(feed_version, attrs) do
    feed_version
    |> cast(attrs, [:version, :feed_date, :file_path, :is_active])
    |> validate_required([:version, :feed_date, :file_path])
  end
end
