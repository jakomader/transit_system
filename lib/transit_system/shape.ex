defmodule TransitSystem.Shape do
  use Ecto.Schema
  import Ecto.Changeset

  schema "shapes" do
     field :shape_id, :string
     field :shape_pt_lat, :float
     field :shape_pt_lon, :float
     field :shape_pt_sequence, :integer
     field :shape_dist_travelled, :float

    belongs_to :feed_version, TransitSystem.FeedVersion, define_field: false
     field :feed_version_id, :id

    timestamps()
  end

  def changeset(shape, attrs) do
    shape
    |> cast(attrs, [
      :feed_version_id,
      :shape_id,
      :shape_pt_lat,
      :shape_pt_lon,
      :shape_pt_sequence,
      :shape_dist_travelled
    ])
    |> validate_required([
      :feed_version_id,
      :shape_id,
      :shape_pt_lat,
      :shape_pt_lon,
      :shape_pt_sequence
    ])
  end
end
