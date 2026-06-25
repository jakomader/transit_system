defmodule TransitSystem.RouteQueries do
  import Ecto.Query
  alias TransitSystem.Repo
  alias TransitSystem.{Route, Stop, StopTime, Trip}

  def list_routes(opts \\ []) do
    Route
    |> filter_by_transport_type(opts[:transport_type])
    |> search_by_short_name(opts[:search_short_name])
    |> search_by_long_name(opts[:search_long_name])
    |> apply_sorting(opts[:sort_by])
    |> apply_limit(opts[:limit])
    |> apply_offset(opts[:offset])
    |> Repo.all()
  end

  def get_route_with_det(route_id) do
    route = Repo.get!(Route, route_id)
    start_stops =
      from(t in Trip,
          join: st in StopTime,
          on: st.trip_id == t.trip_id,
          join: s in Stop,
          on: s.stop_id == st.stop_id,
          where: t.route_id == ^route_id and st.stop_sequence == 0,
          distinct: true,
          select: %{stop_id: s.stop_id, stop_name: s.stop_name, direction: t.direction_id}
      )
      |> Repo.all()

    #purpose: retrieve end stop
    max_stop_seq_query =
      from(st in StopTime,
          join: t in Trip,
          on: t.trip_id == st.trip_id,
          where: t.route_id == ^route_id,
          group_by: st.trip_id,
          select: %{trip_id: st.trip_id, max_seq: max(st.stop_sequence)}
      )

    end_stops =
      from(st in StopTime,
          join: t in Trip,
          on: t.trip_id == st.trip_id,
          join: s in Stop,
          on: s.stop_id == st.stop_id,
          join: ms in subquery(max_stop_seq_query),
          on: ms.trip_id == st.trip_id and ms.max_seq == st.stop_sequence,
          where: t.route_id == ^route_id,
          distinct: true,
          select: %{stop_id: s.stop_id, stop_name: s.stop_name, direction: t.direction_id}
      )
      |>Repo.all()
    trip_count = Repo.aggregate(from(t in Trip, where: t.route_id == ^route_id), :count, :trip_id)
    distance = calculate_route_dist(route_id)

    Map.merge(route, %{
      start_stops: start_stops,
      end_stops: end_stops,
      trip_count: trip_count,
      distance: distance
    })

  end

  defp filter_by_transport_type(query, nil), do: query
  defp filter_by_transport_type(query, type) do
    from(r in query, where: r.transport_type == ^type)
  end

  defp search_by_short_name(query, nil), do: query
  defp search_by_short_name(query, search) do
    search_pattern = "%#{search}%"
    from(r in query, where: ilike(r.route_short_name, ^search_pattern))
  end
    defp search_by_long_name(query, nil), do: query
  defp search_by_long_name(query, search) do
    search_pattern = "%#{search}%"
    from(r in query, where: ilike(r.route_long_name, ^search_pattern))
  end

  defp apply_sorting(query, nil), do: query
  defp apply_sorting(query, "name") do
    from(r in query, order_by: [asc: r.route_long_name])
  end

  defp apply_sorting(query, "name_desc") do
    from(r in query, order_by: [desc: r.route_long_name])
  end

  defp apply_sorting(query, _), do: query

  defp apply_limit(query, nil), do: query
  defp apply_limit(query, limit), do: from(q in query, limit: ^limit)

  defp apply_offset(query, nil), do: query
  defp apply_offset(query, offset), do: from(q in query, offset: ^offset)

  defp calculate_route_dist(route_id) do
    from(t in Trip,
        join: st in StopTime,
        on: st.trip_id == t.trip_id,
        where: t.route_id == ^route_id and not is_nil(st.shape_dist_traveled),
        select: max(st.shape_dist_traveled)
    )
    |> Repo.one()
    |> case do
      nil -> 0.0
      val -> val
    end
  end
end
