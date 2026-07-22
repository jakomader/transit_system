defmodule TransitSystem.TripPlanner do
  import Ecto.Query
  alias TransitSystem.Repo
  alias TransitSystem.{Stop, Trip, StopTime, Route}

  @max_transfer_distance 500.0
  @transfer_time 180

  def find_trips(from_stop_id, to_stop_id, opts \\ []) do
    limit = Keyword.get(opts, :limit, 3)

    direct_trips = find_direct_trips(from_stop_id, to_stop_id)
    single_transfer_trips = find_single_transfer_trips(from_stop_id, to_stop_id, limit)
    double_transfer_trips = find_double_transfer_trips(from_stop_id, to_stop_id, limit)

    direct_trips
    |> Kernel.++(single_transfer_trips)
    |> Kernel.++(double_transfer_trips)
    |> Enum.sort_by(& &1.total_time)
    |> Enum.take(limit)
  end

  defp find_direct_trips(from_stop_id, to_stop_id) do
    from_stop = Repo.get(Stop, from_stop_id)
    to_stop = Repo.get(Stop, to_stop_id)

    unless from_stop && to_stop do
      []
    else
      direct_trips_query(from_stop_id, to_stop_id)
      |> Repo.all()
      |> wrap_trips()
    end
  end

  defp direct_trips_query(from_id, to_id) do
    from(t in Trip,
      join: st1 in StopTime,
      on: st1.trip_id == t.trip_id and st1.stop_id == ^from_id,
      join: st2 in StopTime,
      on: st2.trip_id == t.trip_id and st2.stop_id == ^to_id,
      join: r in Route,
      on: r.route_id == t.route_id,
      where: st1.stop_sequence < st2.stop_sequence,
      select: %{
        trip_id: t.trip_id,
        route_id: t.route_id,
        route_name: r.route_long_name,
        departure_time: st1.departure_time_sec,
        arrival_time: st2.arrival_time_sec,
        duration: st2.arrival_time_sec - st1.departure_time_sec,
        transfers: 0,
        from_stop_id: st1.stop_id,
        to_stop_id: st2.stop_id
      },
      order_by: [asc: st1.departure_time_sec]
    )
  end

  defp wrap_trips(trips) do
    Enum.map(trips, fn trip ->
      stops = get_leg_stops(trip.trip_id, trip.from_stop_id, trip.to_stop_id)
      Map.merge(trip, %{total_time: trip.duration, stops: stops})
    end)
  end

  defp find_single_transfer_trips(from_stop_id, to_stop_id, limit) do
    from_stop = Repo.get(Stop, from_stop_id)
    to_stop = Repo.get(Stop, to_stop_id)

    unless from_stop && to_stop do
      []
    else
      nearby_origin = find_nearby_stops(from_stop.stop_lat, from_stop.stop_lon)
      nearby_dest = find_nearby_stops(to_stop.stop_lat, to_stop.stop_lon)

      boarding_ids = Enum.map(nearby_origin, & &1.stop_id)
      alighting_ids = Enum.map(nearby_dest, & &1.stop_id)

      leg1_query =
        from(t in Trip,
          join: st1 in StopTime,
          on: st1.trip_id == t.trip_id,
          join: st2 in StopTime,
          on: st2.trip_id == t.trip_id,
          join: r in Route,
          on: r.route_id == t.route_id,
          where: st1.stop_id in ^boarding_ids and st2.stop_sequence > st1.stop_sequence,
          distinct: [st1.stop_id, st2.stop_id, t.route_id],
          select: %{
            trip_id: t.trip_id,
            route_id: t.route_id,
            route_name: r.route_long_name,
            departure_time: st1.departure_time_sec,
            arrival_time: st2.arrival_time_sec,
            duration: st2.arrival_time_sec - st1.departure_time_sec,
            transfers: 0,
            from_stop_id: st1.stop_id,
            to_stop_id: st2.stop_id
          },
          order_by: [st1.stop_id, st2.stop_id, t.route_id, asc: st1.departure_time_sec]
        )

      all_leg1s = Repo.all(leg1_query)

      min_leg1_arr = all_leg1s |> Enum.map(& &1.arrival_time) |> Enum.min(&<=/2, fn -> nil end)

      leg2_query =
        if is_nil(min_leg1_arr) do
          nil
        else
          min_dep = min_leg1_arr + @transfer_time
          from(t in Trip,
            join: st1 in StopTime,
            on: st1.trip_id == t.trip_id,
            join: st2 in StopTime,
            on: st2.trip_id == t.trip_id,
            join: r in Route,
            on: r.route_id == t.route_id,
            where: st2.stop_id in ^alighting_ids and
                   st1.stop_sequence < st2.stop_sequence and
                   st1.departure_time_sec >= ^min_dep,
            distinct: [st1.stop_id, st2.stop_id, t.route_id],
            select: %{
              trip_id: t.trip_id,
              route_id: t.route_id,
              route_name: r.route_long_name,
              departure_time: st1.departure_time_sec,
              arrival_time: st2.arrival_time_sec,
              duration: st2.arrival_time_sec - st1.departure_time_sec,
              transfers: 0,
              from_stop_id: st1.stop_id,
              to_stop_id: st2.stop_id
            },
            order_by: [st1.stop_id, st2.stop_id, t.route_id, asc: st1.departure_time_sec]
          )
        end

      all_leg2s = if leg2_query, do: Repo.all(leg2_query), else: []

      leg1_dests = all_leg1s |> Enum.map(& &1.to_stop_id) |> Enum.uniq()

      nearby_map = find_all_nearby_stops(leg1_dests)

      # Group all_leg2s by start stop for fast lookup
      leg2_by_src = Enum.group_by(all_leg2s, & &1.from_stop_id)

      transfer_options =
        Map.new(nearby_map, fn {t1_id, nearby_list} ->
          t1_info = Enum.find(nearby_list, &(&1.stop_id == t1_id))

          options =
            Enum.map(nearby_list, fn t2_info ->
              dist =
                if t1_id == t2_info.stop_id do
                  0.0
                else
                  haversine_distance(
                    t1_info.stop_lat,
                    t1_info.stop_lon,
                    t2_info.stop_lat,
                    t2_info.stop_lon
                  )
                end

              %{t2_id: t2_info.stop_id, distance: dist, name: t2_info.stop_name}
            end)

          {t1_id, options}
        end)

      # Build stop names map
      leg2_origins = all_leg2s |> Enum.map(& &1.from_stop_id) |> Enum.uniq()
      all_stop_ids = (boarding_ids ++ alighting_ids ++ leg1_dests ++ leg2_origins) |> Enum.uniq()

      stop_name_map =
        if all_stop_ids != [] do
          from(s in Stop, where: s.stop_id in ^all_stop_ids, select: {s.stop_id, s.stop_name})
          |> Repo.all()
          |> Map.new()
        else
          %{}
        end

      alighting_set = MapSet.new(alighting_ids)

      candidates =
        for leg1 <- all_leg1s,
            not MapSet.member?(alighting_set, leg1.to_stop_id),
            options = Map.get(transfer_options, leg1.to_stop_id, []),
            option <- options,
            leg2s_for_t2 = Map.get(leg2_by_src, option.t2_id, []),
            leg2s_for_t2 != [] do
          walking_time = if option.distance == 0.0, do: 0, else: round(option.distance / 1.3)
          leg2_min_dep = leg1.arrival_time + @transfer_time + walking_time

          for leg2 <- leg2s_for_t2,
              leg2.route_id != leg1.route_id,
              leg2.departure_time >= leg2_min_dep do
            total_time = leg2.arrival_time - leg1.departure_time

            %{
              leg1: leg1,
              leg2: leg2,
              t1_id: leg1.to_stop_id,
              t2_id: option.t2_id,
              t2_name: option.name,
              distance: option.distance,
              walking_time: walking_time,
              total_time: total_time
            }
          end
        end
        |> List.flatten()
        |> Enum.sort_by(& &1.total_time)
        |> Enum.take(limit)

      Enum.map(candidates, fn c ->
        %{
          leg1: leg1,
          leg2: leg2,
          t1_id: t1_id,
          t2_id: t2_id,
          t2_name: t2_name,
          walking_time: walking_time
        } = c

        t1_name = Map.get(stop_name_map, t1_id, "")

        leg1_stops = get_leg_stops(leg1.trip_id, leg1.from_stop_id, leg1.to_stop_id)
        leg2_stops = get_leg_stops(leg2.trip_id, leg2.from_stop_id, leg2.to_stop_id)

        transfer_stops =
          if t1_id == t2_id do
            [
              %{
                stop_id: t1_id,
                name: t1_name,
                arrival_time: leg1.arrival_time,
                departure_time: leg2.departure_time
              }
            ]
          else
            [
              %{
                stop_id: t1_id,
                name: t1_name,
                arrival_time: leg1.arrival_time,
                departure_time: nil
              },
              %{
                stop_id: t2_id,
                name: t2_name,
                arrival_time: leg1.arrival_time + walking_time,
                departure_time: leg2.departure_time
              }
            ]
          end

        all_stops = Enum.drop(leg1_stops, -1) ++ transfer_stops ++ Enum.drop(leg2_stops, 1)

        %{
          trip_id: nil,
          route_id: nil,
          route_name: "#{leg1.route_name} -> #{leg2.route_name}",
          departure_time: leg1.departure_time,
          arrival_time: leg2.arrival_time,
          duration: c.total_time,
          transfers: 1,
          total_time: c.total_time,
          stops: all_stops
        }
      end)
    end
  end

  defp find_double_transfer_trips(from_stop_id, to_stop_id, limit) do
    from_stop = Repo.get(Stop, from_stop_id)
    to_stop = Repo.get(Stop, to_stop_id)

    unless from_stop && to_stop do
      []
    else
      nearby_origin = find_nearby_stops(from_stop.stop_lat, from_stop.stop_lon)
      nearby_dest = find_nearby_stops(to_stop.stop_lat, to_stop.stop_lon)

      boarding_ids = Enum.map(nearby_origin, & &1.stop_id)
      alighting_ids = Enum.map(nearby_dest, & &1.stop_id)

      leg1_query =
        from(t in Trip,
          join: st1 in StopTime,
          on: st1.trip_id == t.trip_id,
          join: st2 in StopTime,
          on: st2.trip_id == t.trip_id,
          join: r in Route,
          on: r.route_id == t.route_id,
          where: st1.stop_id in ^boarding_ids and st2.stop_sequence > st1.stop_sequence,
          distinct: [st1.stop_id, st2.stop_id, t.route_id],
          select: %{
            trip_id: t.trip_id,
            route_id: t.route_id,
            route_name: r.route_long_name,
            route_short_name: r.route_short_name,
            departure_time: st1.departure_time_sec,
            arrival_time: st2.arrival_time_sec,
            duration: st2.arrival_time_sec - st1.departure_time_sec,
            transfers: 0,
            from_stop_id: st1.stop_id,
            to_stop_id: st2.stop_id
          },
          order_by: [st1.stop_id, st2.stop_id, t.route_id, asc: st1.departure_time_sec]
        )

      all_leg1s = Repo.all(leg1_query)
      leg1_t1_ids = all_leg1s |> Enum.map(& &1.to_stop_id) |> Enum.uniq()

      leg3_query =
        from(t in Trip,
          join: st1 in StopTime,
          on: st1.trip_id == t.trip_id,
          join: st2 in StopTime,
          on: st2.trip_id == t.trip_id,
          join: r in Route,
          on: r.route_id == t.route_id,
          where: st2.stop_id in ^alighting_ids and st1.stop_sequence < st2.stop_sequence,
          distinct: [st1.stop_id, st2.stop_id, t.route_id],
          select: %{
            trip_id: t.trip_id,
            route_id: t.route_id,
            route_name: r.route_long_name,
            route_short_name: r.route_short_name,
            departure_time: st1.departure_time_sec,
            arrival_time: st2.arrival_time_sec,
            duration: st2.arrival_time_sec - st1.departure_time_sec,
            transfers: 0,
            from_stop_id: st1.stop_id,
            to_stop_id: st2.stop_id
          },
          order_by: [st1.stop_id, st2.stop_id, t.route_id, asc: st1.departure_time_sec]
        )

      all_leg3s = Repo.all(leg3_query)
      leg3_t2_ids = all_leg3s |> Enum.map(& &1.from_stop_id) |> Enum.uniq()

      # Time bounds optimization for leg2
      min_leg1_arr = all_leg1s |> Enum.map(& &1.arrival_time) |> Enum.min(&<=/2, fn -> nil end)
      max_leg3_dep = all_leg3s |> Enum.map(& &1.departure_time) |> Enum.max(&>=/2, fn -> nil end)

      min_dep = if min_leg1_arr, do: min_leg1_arr + @transfer_time, else: nil
      max_arr = if max_leg3_dep, do: max_leg3_dep - @transfer_time, else: nil

      # Find stops within 500m of leg1 destinations
      leg1_dests_nearby_map = find_all_nearby_stops(leg1_t1_ids)
      leg2_allowed_origins =
        leg1_dests_nearby_map
        |> Map.values()
        |> List.flatten()
        |> Enum.map(& &1.stop_id)
        |> Enum.uniq()

      # Find stops within 500m of leg3 origins
      leg3_origins_nearby_map = find_all_nearby_stops(leg3_t2_ids)
      leg2_allowed_dests =
        leg3_origins_nearby_map
        |> Map.values()
        |> List.flatten()
        |> Enum.map(& &1.stop_id)
        |> Enum.uniq()

      # Query leg2s
      all_leg2s =
        if is_nil(min_dep) or is_nil(max_arr) or min_dep > max_arr or leg1_t1_ids == [] or leg3_t2_ids == [] do
          []
        else
          batch_leg2(leg2_allowed_origins, leg2_allowed_dests, [], min_dep, max_arr)
        end

      # Construct transfer options
      leg1_transfer_options =
        Map.new(leg1_dests_nearby_map, fn {t1_id, nearby_list} ->
          t1_info = Enum.find(nearby_list, &(&1.stop_id == t1_id))

          options =
            Enum.map(nearby_list, fn s2_info ->
              dist =
                if t1_id == s2_info.stop_id do
                  0.0
                else
                  haversine_distance(
                    t1_info.stop_lat,
                    t1_info.stop_lon,
                    s2_info.stop_lat,
                    s2_info.stop_lon
                  )
                end

              %{t2_id: s2_info.stop_id, distance: dist, name: s2_info.stop_name}
            end)

          {t1_id, options}
        end)

      leg3_transfer_options =
        Enum.reduce(leg3_origins_nearby_map, %{}, fn {t2_walk_id, nearby_list}, acc ->
          t2_walk_info = Enum.find(nearby_list, &(&1.stop_id == t2_walk_id))

          Enum.reduce(nearby_list, acc, fn s2_info, inner_acc ->
            t2_id = s2_info.stop_id

            dist =
              if t2_id == t2_walk_id do
                0.0
              else
                haversine_distance(
                  t2_walk_info.stop_lat,
                  t2_walk_info.stop_lon,
                  s2_info.stop_lat,
                  s2_info.stop_lon
                )
              end

            item = %{t2_walk_id: t2_walk_id, distance: dist, name: t2_walk_info.stop_name}
            Map.update(inner_acc, t2_id, [item], &[item | &1])
          end)
        end)

      # Build name map for all stops
      leg2_origins = all_leg2s |> Enum.map(& &1.from_stop_id) |> Enum.uniq()
      leg2_dests = all_leg2s |> Enum.map(& &1.to_stop_id) |> Enum.uniq()

      all_stop_ids =
        (boarding_ids ++
           alighting_ids ++
           leg1_t1_ids ++
           leg3_t2_ids ++ leg2_allowed_origins ++ leg2_allowed_dests ++ leg2_origins ++ leg2_dests)
        |> Enum.uniq()

      stop_name_map =
        if all_stop_ids != [] do
          from(s in Stop, where: s.stop_id in ^all_stop_ids, select: {s.stop_id, s.stop_name})
          |> Repo.all()
          |> Map.new()
        else
          %{}
        end

      leg2_by_src = Enum.group_by(all_leg2s, & &1.from_stop_id)
      leg3_by_src = Enum.group_by(all_leg3s, & &1.from_stop_id)
      alighting_set = MapSet.new(alighting_ids)

      candidates =
        for leg1 <- all_leg1s,
            not MapSet.member?(alighting_set, leg1.to_stop_id),
            opt1 <- Map.get(leg1_transfer_options, leg1.to_stop_id, []),
            leg2s_for_t1_walk = Map.get(leg2_by_src, opt1.t2_id, []),
            leg2s_for_t1_walk != [] do
          w1_time = if opt1.distance == 0.0, do: 0, else: round(opt1.distance / 1.3)
          leg2_min_dep = leg1.arrival_time + @transfer_time + w1_time

          for leg2 <- leg2s_for_t1_walk,
              leg2.route_id != leg1.route_id,
              leg2.departure_time >= leg2_min_dep,
              opt2 <- Map.get(leg3_transfer_options, leg2.to_stop_id, []),
              leg3s_for_t2_walk = Map.get(leg3_by_src, opt2.t2_walk_id, []),
              leg3s_for_t2_walk != [] do
            w2_time = if opt2.distance == 0.0, do: 0, else: round(opt2.distance / 1.3)
            leg3_min_dep = leg2.arrival_time + @transfer_time + w2_time

            for leg3 <- leg3s_for_t2_walk,
                leg3.route_id != leg1.route_id,
                leg3.route_id != leg2.route_id,
                leg3.departure_time >= leg3_min_dep do
              total_time = leg3.arrival_time - leg1.departure_time

              %{
                leg1: leg1,
                leg2: leg2,
                leg3: leg3,
                t1_id: leg1.to_stop_id,
                t1_walk_id: opt1.t2_id,
                t1_walk_name: opt1.name,
                w1_dist: opt1.distance,
                w1_time: w1_time,
                t2_id: leg2.to_stop_id,
                t2_walk_id: opt2.t2_walk_id,
                t2_walk_name: opt2.name,
                w2_dist: opt2.distance,
                w2_time: w2_time,
                total_time: total_time
              }
            end
          end
        end
        |> List.flatten()
        |> Enum.sort_by(& &1.total_time)
        |> Enum.take(limit)

      Enum.map(candidates, fn c ->
        %{
          leg1: leg1,
          leg2: leg2,
          leg3: leg3,
          t1_id: t1_id,
          t1_walk_id: t1_walk_id,
          w1_time: w1_time,
          t2_id: t2_id,
          t2_walk_id: t2_walk_id,
          w2_time: w2_time
        } = c

        t1_name = Map.get(stop_name_map, t1_id, "")
        t1_walk_name = Map.get(stop_name_map, t1_walk_id, "")
        t2_name = Map.get(stop_name_map, t2_id, "")
        t2_walk_name = Map.get(stop_name_map, t2_walk_id, "")

        leg1_stops = get_leg_stops(leg1.trip_id, leg1.from_stop_id, leg1.to_stop_id)
        leg2_stops = get_leg_stops(leg2.trip_id, leg2.from_stop_id, leg2.to_stop_id)
        leg3_stops = get_leg_stops(leg3.trip_id, leg3.from_stop_id, leg3.to_stop_id)

        transfer1_stops =
          if t1_id == t1_walk_id do
            [
              %{
                stop_id: t1_id,
                name: t1_name,
                arrival_time: leg1.arrival_time,
                departure_time: leg2.departure_time
              }
            ]
          else
            [
              %{
                stop_id: t1_id,
                name: t1_name,
                arrival_time: leg1.arrival_time,
                departure_time: nil
              },
              %{
                stop_id: t1_walk_id,
                name: t1_walk_name,
                arrival_time: leg1.arrival_time + w1_time,
                departure_time: leg2.departure_time
              }
            ]
          end

        transfer2_stops =
          if t2_id == t2_walk_id do
            [
              %{
                stop_id: t2_id,
                name: t2_name,
                arrival_time: leg2.arrival_time,
                departure_time: leg3.departure_time
              }
            ]
          else
            [
              %{
                stop_id: t2_id,
                name: t2_name,
                arrival_time: leg2.arrival_time,
                departure_time: nil
              },
              %{
                stop_id: t2_walk_id,
                name: t2_walk_name,
                arrival_time: leg2.arrival_time + w2_time,
                departure_time: leg3.departure_time
              }
            ]
          end

        all_stops =
          Enum.drop(leg1_stops, -1) ++
            transfer1_stops ++
            (leg2_stops |> Enum.drop(1) |> Enum.drop(-1)) ++
            transfer2_stops ++
            Enum.drop(leg3_stops, 1)

        %{
          trip_id: nil,
          route_id: nil,
          #route_name: "#{leg1.route_name} -> #{leg2.route_name} -> #{leg3.route_name}",
          route_name: "#{leg1.route_short_name} -> #{leg2.route_name} -> #{leg3.route_short_name}",
          departure_time: leg1.departure_time,
          arrival_time: leg3.arrival_time,
          duration: c.total_time,
          transfers: 2,
          total_time: c.total_time,
          stops: all_stops
        }
      end)
    end
  end

  defp batch_leg2(origin_ids, dest_ids, excluded_route_ids, min_dep, max_arr) do
    from(t in Trip,
      join: st1 in StopTime,
      on: st1.trip_id == t.trip_id,
      join: st2 in StopTime,
      on: st2.trip_id == t.trip_id,
      join: r in Route,
      on: r.route_id == t.route_id,
      where:
        st1.stop_id in ^origin_ids and
          st2.stop_id in ^dest_ids and
          st1.stop_sequence < st2.stop_sequence and
          st1.departure_time_sec >= ^min_dep and
          st2.arrival_time_sec <= ^max_arr and
          t.route_id not in ^excluded_route_ids,
      distinct: [st1.stop_id, st2.stop_id, t.route_id],
      select: %{
        trip_id: t.trip_id,
        route_id: t.route_id,
        route_name: r.route_long_name,
        departure_time: st1.departure_time_sec,
        arrival_time: st2.arrival_time_sec,
        duration: st2.arrival_time_sec - st1.departure_time_sec,
        transfers: 0,
        from_stop_id: st1.stop_id,
        to_stop_id: st2.stop_id
      },
      order_by: [st1.stop_id, st2.stop_id, t.route_id, asc: st1.departure_time_sec]
    )
    |> Repo.all()
  end

  defp find_all_nearby_stops(stop_ids) do
    if stop_ids == [] do
      %{}
    else
      stops_info =
        from(s in Stop,
          where: s.stop_id in ^stop_ids,
          select: {s.stop_id, s.stop_name, s.stop_lat, s.stop_lon}
        )
        |> Repo.all()
        |> Map.new(fn {id, name, lat, lon} ->
          {id, %{stop_id: id, stop_name: name, stop_lat: lat, stop_lon: lon}}
        end)

      initial_map = Map.new(stops_info, fn {id, info} -> {id, [info]} end)

      delta_lat = 500.0 / 111_320.0
      delta_lon = 500.0 / (111_320.0 * 0.5)

      query =
        from(s1 in Stop,
          join: s2 in Stop,
          on:
            s1.stop_id != s2.stop_id and
              s2.stop_lat >= s1.stop_lat - ^delta_lat and
              s2.stop_lat <= s1.stop_lat + ^delta_lat and
              s2.stop_lon >= s1.stop_lon - ^delta_lon and
              s2.stop_lon <= s1.stop_lon + ^delta_lon,
          where: s1.stop_id in ^stop_ids,
          select:
            {s1.stop_id, s1.stop_lat, s1.stop_lon, s2.stop_id, s2.stop_name, s2.stop_lat,
             s2.stop_lon}
        )

      Repo.all(query)
      |> Enum.filter(fn {_s1_id, s1_lat, s1_lon, _s2_id, _s2_name, s2_lat, s2_lon} ->
        haversine_distance(s1_lat, s1_lon, s2_lat, s2_lon) <= @max_transfer_distance
      end)
      |> Enum.reduce(initial_map, fn {s1_id, _, _, s2_id, s2_name, s2_lat, s2_lon}, acc ->
        item = %{stop_id: s2_id, stop_name: s2_name, stop_lat: s2_lat, stop_lon: s2_lon}
        list = Map.get(acc, s1_id, [])

        if Enum.any?(list, &(&1.stop_id == s2_id)) do
          acc
        else
          Map.put(acc, s1_id, [item | list])
        end
      end)
    end
  end

  defp find_nearby_stops(lat, lon) do
    delta_lat = @max_transfer_distance / 111_320.0
    # delta_lat = 500 / 111320 ~~ 0.00449
    delta_lon = @max_transfer_distance / (111_320.0 * :math.cos(lat * :math.pi() / 180.0))

    #rectangle of search area
    lat_min = lat - delta_lat
    lat_max = lat + delta_lat
    lon_min = lon - delta_lon
    lon_max = lon + delta_lon
    #rectangle is not a cirle, that's why, for instance, in edges the distance will be higher than @max_transfer_distance
    from(s in Stop,
      where:
        s.stop_lat >= ^lat_min and s.stop_lat <= ^lat_max and
          s.stop_lon >= ^lon_min and s.stop_lon <= ^lon_max
    )
    |> Repo.all()
    |> Enum.filter(fn s ->
      haversine_distance(lat, lon, s.stop_lat, s.stop_lon) <= @max_transfer_distance
    end)
  end

  defp get_leg_stops(trip_id, from_stop_id, to_stop_id) do
    seq_query =
      from(st in StopTime,
        where: st.trip_id == ^trip_id and st.stop_id in ^[from_stop_id, to_stop_id],
        order_by: [asc: st.stop_sequence],
        select: %{stop_id: st.stop_id, seq: st.stop_sequence}
      )

    seqs = Repo.all(seq_query)

    case seqs do
      [%{seq: from_seq}, %{seq: to_seq}] ->
        from(
          st in StopTime,
          join: s in Stop,
          on: s.stop_id == st.stop_id,
          where:
            st.trip_id == ^trip_id and
              st.stop_sequence >= ^from_seq and
              st.stop_sequence <= ^to_seq,
          order_by: [asc: st.stop_sequence],
          select: %{
            stop_id: s.stop_id,
            name: s.stop_name,
            arrival_time: st.arrival_time_sec,
            departure_time: st.departure_time_sec,
            stop_sequence: st.stop_sequence
          }
        )
        |> Repo.all()
        |> Enum.map(fn stop ->
          stop
          |> Map.put(
            :arrival_time,
            if(stop.stop_sequence == from_seq, do: nil, else: stop.arrival_time)
          )
          |> Map.put(
            :departure_time,
            if(stop.stop_sequence == to_seq, do: nil, else: stop.departure_time)
          )
          |> Map.drop([:stop_sequence])
        end)

      _ ->
        []
    end
  end

  defp haversine_distance(lat1, lon1, lat2, lon2) do
    dlat = (lat2 - lat1) * :math.pi() / 180
    dlon = (lon2 - lon1) * :math.pi() / 180

    a =
      :math.sin(dlat / 2) * :math.sin(dlat / 2) +
        :math.cos(lat1 * :math.pi() / 180) * :math.cos(lat2 * :math.pi() / 180) *
          :math.sin(dlon / 2) * :math.sin(dlon / 2)

    c = 2 * :math.atan2(:math.sqrt(a), :math.sqrt(1 - a))
    6_371_000 * c
  end
end
