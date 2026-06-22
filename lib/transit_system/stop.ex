defmodule TransitSystem.Stop do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:stop_id, :id, autogenerate: false}
  @derive {Phoenix.Param, key: :stop_id}
  @derive {Jason.Encoder, only: [
    :stop_id,
    :stop_code,
    :stop_name,
    :stop_lat,
    :stop_lon,
    :location_type,
    :wheelchair_boarding,
    :transport_type,
    :feed_version_id
  ]}

  schema "stops" do
    field :stop_code, :string
    field :stop_name, :string
    field :stop_lat, :float
    field :stop_lon, :float
    field :location_type, :integer
    field :wheelchair_boarding, :integer
    field :transport_type, :string

    belongs_to :feed_version, TransitSystem.FeedVersion, define_field: false
    field :feed_version_id, :id

    has_many :stop_times, TransitSystem.StopTime, foreign_key: :stop_id

    timestamps()
  end

  def changeset(stop, attrs) do
    stop
    |> cast(attrs, [
    :stop_id,
    :feed_version_id,
    :stop_code,
    :stop_name,
    :stop_lat,
    :stop_lon,
    :location_type,
    :wheelchair_boarding,
    :transport_type
    ])
    |> validate_required([:stop_id, :feed_version_id])
  end
end
