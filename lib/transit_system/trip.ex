defmodule TransitSystem.Trip do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:trip_id, :id, autogenerate: false}
  @derive {Phoenix.Param, key: :trip_id}
  @derive {Jason.Encoder, only: [
    :trip_id,
    :service_id,
    :direction_id,
    :shape_id,
    :feed_version_id,
    :route_id
  ]}

  schema "trips" do
    field :service_id, :integer
    field :direction_id, :integer
    field :shape_id, :string

    belongs_to :feed_version, TransitSystem.FeedVersion, define_field: false
    field :feed_version_id, :id

    belongs_to :route, TransitSystem.Route, define_field: false
    field :route_id, :id

    has_many :stop_times, TransitSystem.StopTime, foreign_key: :trip_id

    timestamps()
  end

  def changeset(route, attrs) do
    route
    |> cast(attrs, [
    :trip_id,
    :feed_version_id,
    :route_id,
    :service_id,
    :direction_id,
    :shape_id
    ])
    |> validate_required([:trip_id, :feed_version_id, :route_id])
  end
end
