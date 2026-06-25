defmodule TransitSystemWeb.Schema.Types do
  use Absinthe.Schema.Notation

  alias TransitSystem.Repo
  import Ecto.Query

  object :stop do
    field :stop_id, non_null(:id)
    field :stop_code, :string
    field :stop_name, :string
    field :stop_lat, :float
    field :stop_lon, :float
    field :location_type, :integer
    field :wheelchair_boarding, :integer
    field :transport_type, :string

    field :stop_times, list_of(:stop_time) do
      resolve(fn stop, _args, _ ->
        stop_times =
          from(st in TransitSystem.StopTime, where: st.stop_id == ^stop.stop_id)
          |> Repo.all()

        {:ok, stop_times}
      end)
    end
  end

  object :stop_time do
      field :trip_id, non_null(:id)
    field :stop_id, non_null(:id)
    field :arrival_time_sec, :integer
    field :departure_time_sec, :integer
    field :stop_sequence, :integer
    field :shape_id, :string
    field :shape_dist_traveled, :float
  end

  object :route do
    field :route_id, non_null(:id)
    field :agency_id, :string
    field :route_short_name, :string
    field :route_long_name, :string
    field :route_type, :integer
    field :transport_type, :string
    field :circular, :boolean
    field :urban, :boolean
    field :night, :boolean

    field :trips, list_of(:trip) do
      resolve(fn route, _args, _ ->
        trips = from(t in TransitSystem.Trip, where: t.route_id == ^route.route_id)
        |> Repo.all()
        {:ok, trips}
      end)
    end

    field :start_stops, list_of(:stop_info) do
      resolve(fn route, _args, _ ->
        start_stops =
          from(t in TransitSystem.Trip,
              join: st in TransitSystem.StopTime,
              on: st.trip_id == t.trip_id,
              join: s in TransitSystem.Stop,
              on: s.stop_id == st.stop_id,
              where: t.route_id == ^route.route_id and st.stop_sequence == 0,
              distinct: true,
              select: %{stop_id: s.stop_id, stop_name: s.stop_name, direction: t.direction_id}
          )
          |> Repo.all()

          {:ok, start_stops}
      end)
    end

      field :end_stops, list_of(:stop_info) do
      resolve(fn route, _args, _ ->
        max_stop_seq_query =
          from(st in TransitSystem.StopTime,
              join: t in TransitSystem.Trip,
              on: t.trip_id == st.trip_id,
              where: t.route_id == ^route.route_id,
              group_by: st.trip_id,
              select: %{trip_id: st.trip_id, max_seq: max(st.stop_sequence)}
          )

        end_stops =
          from(st in TransitSystem.StopTime,
              join: t in TransitSystem.Trip,
              on: t.trip_id == st.trip_id,
              join: s in TransitSystem.Stop,
              on: s.stop_id == st.stop_id,
              join: ms in subquery(max_stop_seq_query),
              on: ms.trip_id == st.trip_id and ms.max_seq == st.stop_sequence,
              where: t.route_id == ^route.route_id,
              distinct: true,
              select: %{stop_id: s.stop_id, stop_name: s.stop_name, direction: t.direction_id}
          )
          |> Repo.all()

          {:ok, end_stops}
      end)
    end

    field :trip_count, :integer do
        resolve(fn route, _args, _ ->
          count =
            Repo.aggregate(
              from(t in TransitSystem.Trip, where: t.route_id == ^route.route_id),
              :count,
              :trip_id
            )

          {:ok, count}
        end)
      end

      field :distance, :float do
        resolve(fn route, _args, _ ->
          distance =
            from(t in TransitSystem.Trip,
              join: st in TransitSystem.StopTime,
              on: st.trip_id == t.trip_id,
              where: t.route_id == ^route.route_id and not is_nil(st.shape_dist_traveled),
              select: max(st.shape_dist_traveled)
            )
            |> Repo.one()
            |> case do
              nil -> 0.0
              val -> val
            end

          {:ok, distance}
        end)
      end

  end
  object :trip do
    field :trip_id, non_null(:id)
    field :service_id, :integer
    field :direction_id, :integer
    field :shape_id, :string

    field :route, :route do
      resolve(fn trip, _args, _ ->
        route = Repo.get(TransitSystem.Route, trip.route_id)
        {:ok, route}
      end)
    end

  end
  object :stop_info do
    field :stop_id, :id
    field :stop_name, :string
    field :direction, :integer
  end
  object :feed_version do
    field :id, non_null(:id)
    field :version, :string
    field :feed_date, :string
    field :file_path, :string
    field :is_active, :boolean
  end

  object :trip_option do
    field :route_name, :string
    field :departure_time, :integer
    field :arrival_time, :integer
    field :duration, :integer
    field :transfers, :integer
    field :stops, list_of(:trip_stop)
  end

  object :trip_stop do
    field :stop_id, :integer
    field :name, :string
    field :arrival_time, :integer
    field :departure_time, :integer
  end

  input_object :stop_input do
    field :stop_code, :string
    field :stop_name, non_null(:string)
    field :stop_lat, non_null(:float)
    field :stop_lon, non_null(:float)
    field :location_type, :integer
    field :wheelchair_boarding, :integer
    field :transport_type, :string
  end

  input_object :route_input do
    field :agency_id, :string
    field :route_short_name, :string
    field :route_long_name, :string
    field :route_type, :integer
    field :transport_type, :string
    field :circular, :boolean
    field :urban, :boolean
    field :night, :boolean
  end

  input_object :trip_input do
    field :route_id, non_null(:id)
    field :service_id, :integer
    field :direction_id, :integer
    field :shape_id, :string
  end
end
