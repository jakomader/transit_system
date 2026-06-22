defmodule TransitSystem.StopTime do
  use Ecto.Schema
  import Ecto.Changeset

  @derive {Jason.Encoder, only: [
    :arrival_time_sec,
    :departure_time_sec,
    :stop_sequence,
    :shape_id,
    :feed_version_id,
    :shape_dist_travelled,
    :trip_id,
    :stop_id
  ]}

  schema "stop_times" do
    field :arrival_time_sec, :integer
    field :departure_time_sec, :integer
    field :stop_sequence, :integer
    field :shape_id, :string
    field :shape_dist_travelled, :float

    belongs_to :trip, TransitSystem.Trip, define_field: false, references: :trip_id
    field :trip_id, :id

    belongs_to :stop, TransitSystem.Stop, define_field: false, references: :stop_id
    field :stop_id, :id

    belongs_to :feed_version, TransitSystem.FeedVersion, define_field: false
    field :feed_version_id, :id


    timestamps()
  end

  def changeset(route, attrs) do
    route
    |> cast(attrs, [
    :feed_version_id,
    :trip_id,
    :stop_id,
    :arrival_time_sec,
    :departure_time_sec,
    :stop_sequence,
    :shape_id,
    :shape_dist_travelled
    ])
    |> validate_required([:feed_version_id, :trip_id, :stop_id, :arrival_time_sec, :departure_time_sec, :stop_sequence])
  end
end
