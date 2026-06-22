defmodule TransitSystem.Route do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:route_id, :id, autogenerate: false}
  @derive {Phoenix.Param, key: :route_id}
  @derive {Jason.Encoder, only: [
    :route_id,
    :agency_id,
    :route_short_name,
    :route_long_name,
    :route_type,
    :transport_type,
    :circular,
    :urban,
    :night,
    :feed_version_id
  ]}

  schema "routes" do
    field :agency_id, :string
    field :route_short_name, :string
    field :route_long_name, :string
    field :route_type, :integer
    field :transport_type, :string
    field :circular, :boolean
    field :urban, :boolean
    field :night, :boolean

    belongs_to :feed_version, TransitSystem.FeedVersion, define_field: false
    field :feed_version_id, :id
    has_many :trips, TransitSystem.Trip, foreign_key: :route_id

    timestamps()
  end

  def changeset(route, attrs) do
    route
    |> cast(attrs, [
    :route_id,
    :feed_version_id,
    :agency_id,
    :route_short_name,
    :route_long_name,
    :route_type,
    :transport_type,
    :circular,
    :urban,
    :night
    ])
    |> validate_required([:route_id, :feed_version_id])
  end
end
