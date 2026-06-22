defmodule TransitSystem.GtfsImporter do
  import Ecto.Query
  alias TransitSystem.Repo
  alias TransitSystem.{FeedVersion, Route, Stop, Trip, StopTime, Shape}

  @feed_url "https://transport.orgp.spb.ru/Portal/transport/internalapi/gtfs/feed.zip"
  @batch_size 1000

  defp concurrency() do
    pool_size = Repo.config()[:pool_size] || 10
    desired = System.schedulers_online() * 2
    max(1, min(desired, pool_size))
  end

  def import_from_url do
    tmp_dir = System.tmp_dir!()
    zip_path = Path.join(tmp_dir, "feed_#{System.system_time(:second)}.zip")

    case Req.get(@feed_url, connect_options: [transport_opts: [verify: :verify_none]]) do
      {:ok, %{status: 200, body: body}} ->
        File.write!(zip_path, body)
        result = import_from_file(zip_path)
        File.rm!(zip_path)
        result

      {:error, reason} ->
        {:error, "Failed to download feed: #{inspect(reason)}"}

      %{status: status} ->
        {:error, "Unexpected status: #{status}"}
    end
  end

  def import_from_file(zip_path) do
    tmp_dir = System.tmp_dir!()
    extract_dir = Path.join(tmp_dir, "gtfs_extract_#{System.system_time(:second)}")
    File.mkdir_p!(extract_dir)

    case System.cmd("unzip", ["-o", zip_path, "-d", extract_dir]) do
      {_, 0} ->
        result = import_from_dir(extract_dir)
        File.rm_rf!(extract_dir)
        result

      {error, _code} ->
        File.rm_rf!(extract_dir)
        {:error, "Failed to unzip: #{error}"}
    end
  end

  def import_from_dir(dir) do
    # Prepare DB: set replication role and truncate tables first. Do not wrap
    # the bulk imports in a single transaction: that would hold the connection
    # and block parallel inserts (they need separate connections).
    Repo.query!("SET session_replication_role = 'replica'", [])
    Repo.query!("TRUNCATE stop_times, trips, shapes, stops, routes CASCADE", [])

    feed_version = create_feed_version(dir)

    # Perform heavy inserts outside of any long-lived transaction so worker
    # tasks can check out connections concurrently.
    import_routes(dir, feed_version)
    import_stops(dir, feed_version)
    import_shapes(dir, feed_version)
    import_trips(dir, feed_version)
    import_stop_times(dir, feed_version)

    Repo.query!("SET session_replication_role = 'origin'", [])

    {:ok, feed_version}
  end

  defp create_feed_version(dir) do
    now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
    version = Calendar.strftime(now, "%Y%m%d_%H%M%S")
    feed_date = Date.utc_today()

    %{id: id} =
      %FeedVersion{}
      |> FeedVersion.changeset(%{
        version: version,
        feed_date: feed_date,
        file_path: dir,
        is_active: true
      })
      |> Repo.insert!()

    deactivate_old_versions(id)

    Repo.get!(FeedVersion, id)
  end

  defp deactivate_old_versions(current_id) do
    from(fv in FeedVersion, where: fv.id != ^current_id and fv.is_active == true)
    |> Repo.update_all(set: [is_active: false])
  end

  defp import_routes(dir, feed_version) do
    path = Path.join(dir, "routes.txt")

    if File.exists?(path) do
      concurrency = concurrency()
      now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
      path
      |> parse_csv_with_headers()
      |> Enum.map(fn row_map ->
        %{
          route_id: parse_int(row_map["route_id"]),
          feed_version_id: feed_version.id,
          agency_id: row_map["agency_id"],
          route_short_name: row_map["route_short_name"],
          route_long_name: row_map["route_long_name"],
          route_type: parse_int(row_map["route_type"]),
          transport_type: resolve_transport_type(row_map["route_type"]),
          circular: parse_bool(row_map["circular"]),
          urban: parse_bool(row_map["urban"]),
          night: parse_bool(row_map["night"]),
          inserted_at: now,
          updated_at: now
        }
      end)
      |> Enum.uniq_by(& &1.route_id)
      |> Enum.chunk_every(@batch_size)
      |> Task.async_stream(
        fn batch ->
          Repo.insert_all(Route, batch,
            on_conflict: :replace_all,
            conflict_target: :route_id,
            timeout: :infinity
          )
        end,
        max_concurrency: concurrency,
        timeout: :infinity,
        ordered: false
      )
      |> Stream.run()
    end
  end

  defp import_stops(dir, feed_version) do
    path = Path.join(dir, "stops.txt")

    if File.exists?(path) do
      concurrency = concurrency()
      now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
      path
      |> parse_csv_with_headers()
      |> Enum.map(fn row_map ->
        %{
          stop_id: parse_int(row_map["stop_id"]),
          feed_version_id: feed_version.id,
          stop_code: row_map["stop_code"],
          stop_name: row_map["stop_name"],
          stop_lat: parse_float(row_map["stop_lat"]),
          stop_lon: parse_float(row_map["stop_lon"]),
          location_type: parse_int(row_map["location_type"]),
          wheelchair_boarding: parse_int(row_map["wheelchair_boarding"]),
          transport_type: resolve_stop_transport_type(row_map["stop_id"], row_map["stop_name"]),
          inserted_at: now,
          updated_at: now
        }
      end)
      |> Enum.uniq_by(& &1.stop_id)
      |> Enum.chunk_every(@batch_size)
      |> Task.async_stream(
        fn batch ->
          Repo.insert_all(Stop, batch,
            on_conflict: :replace_all,
            conflict_target: :stop_id,
            timeout: :infinity
          )
        end,
        max_concurrency: concurrency,
        timeout: :infinity,
        ordered: false
      )
      |> Stream.run()
    end
  end

  defp import_shapes(dir, feed_version) do
    path = Path.join(dir, "shapes.txt")

    if File.exists?(path) do
      concurrency = concurrency()
      now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
      path
      |> parse_csv_with_headers()
      |> Enum.map(fn row_map ->
        %{
          feed_version_id: feed_version.id,
          shape_id: row_map["shape_id"],
          shape_pt_lat: parse_float(row_map["shape_pt_lat"]),
          shape_pt_lon: parse_float(row_map["shape_pt_lon"]),
          shape_pt_sequence: parse_int(row_map["shape_pt_sequence"]),
          shape_dist_traveled: parse_float(row_map["shape_dist_traveled"]),
          inserted_at: now,
          updated_at: now
        }
      end)
      |> Enum.chunk_every(@batch_size)
      |> Task.async_stream(
        fn batch ->
          Repo.insert_all(Shape, batch, timeout: :infinity)
        end,
        max_concurrency: concurrency,
        timeout: :infinity,
        ordered: false
      )
      |> Stream.run()
    end
  end

  defp import_trips(dir, feed_version) do
    path = Path.join(dir, "trips.txt")

    if File.exists?(path) do
      concurrency = concurrency()
      now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
      path
      |> parse_csv_with_headers()
      |> Enum.map(fn row_map ->
        %{
          trip_id: parse_int(row_map["trip_id"]),
          feed_version_id: feed_version.id,
          route_id: parse_int(row_map["route_id"]),
          service_id: parse_int(row_map["service_id"]),
          direction_id: parse_int(row_map["direction_id"]),
          shape_id: row_map["shape_id"],
          inserted_at: now,
          updated_at: now
        }
      end)
      |> Enum.uniq_by(& &1.trip_id)
      |> Enum.chunk_every(@batch_size)
      |> Task.async_stream(
        fn batch ->
          Repo.insert_all(Trip, batch,
            on_conflict: :replace_all,
            conflict_target: :trip_id,
            timeout: :infinity
          )
        end,
        max_concurrency: concurrency,
        timeout: :infinity,
        ordered: false
      )
      |> Stream.run()
    end
  end

  defp import_stop_times(dir, feed_version) do
    path = Path.join(dir, "stop_times.txt")

    if File.exists?(path) do
      concurrency = concurrency()
      now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

      path
      |> parse_csv_with_headers()
      |> Stream.map(fn row_map ->
        %{
          feed_version_id: feed_version.id,
          trip_id: parse_int(row_map["trip_id"]),
          stop_id: parse_int(row_map["stop_id"]),
          arrival_time_sec: parse_time_to_sec(row_map["arrival_time"]),
          departure_time_sec: parse_time_to_sec(row_map["departure_time"]),
          stop_sequence: parse_int(row_map["stop_sequence"]),
          shape_id: row_map["shape_id"],
          shape_dist_traveled: parse_float(row_map["shape_dist_traveled"]),
          inserted_at: now,
          updated_at: now
        }
      end)
      |> Enum.chunk_every(@batch_size)
      |> Task.async_stream(
        fn batch ->
          Repo.insert_all(StopTime, batch, timeout: :infinity)
        end,
        max_concurrency: concurrency,
        timeout: :infinity,
        ordered: false
      )
      |> Stream.run()
    end
  end

  defp resolve_transport_type("0"), do: "tram"
  defp resolve_transport_type("1"), do: "subway"
  defp resolve_transport_type("2"), do: "rail"
  defp resolve_transport_type("3"), do: "bus"
  defp resolve_transport_type("4"), do: "ferry"
  defp resolve_transport_type("5"), do: "cable_tram"
  defp resolve_transport_type("6"), do: "aerial_lift"
  defp resolve_transport_type("7"), do: "funicular"
  defp resolve_transport_type(_), do: "other"

  defp resolve_stop_transport_type(stop_id, _name) do
    cond do
      is_binary(stop_id) and String.starts_with?(stop_id, "M") -> "subway"
      true -> "bus"
    end
  end

  defp parse_int(nil), do: nil
  defp parse_int(val) when is_integer(val), do: val

  defp parse_int(val) do
    case Integer.parse(to_string(val)) do
      {n, _} -> n
      :error -> nil
    end
  end

  defp parse_float(nil), do: nil
  defp parse_float(val) when is_float(val), do: val

  defp parse_float(val) do
    case Float.parse(to_string(val)) do
      {n, _} -> n
      :error -> nil
    end
  end

  defp parse_bool(nil), do: false
  defp parse_bool("1"), do: true
  defp parse_bool("true"), do: true
  defp parse_bool(_), do: false

  defp parse_time_to_sec(nil), do: 0

  defp parse_time_to_sec(time_str) do
    case String.split(to_string(time_str), ":") do
      [h, m, s] ->
        parse_int(h) * 3600 + parse_int(m) * 60 + parse_int(s)

      [h, m] ->
        parse_int(h) * 3600 + parse_int(m) * 60

      _ ->
        0
    end
  end

  defp read_headers(path) do
    path
    |> File.stream!()
    |> Enum.take(1)
    |> List.first()
    |> String.trim()
    |> String.split(",", trim: true)
  end

  defp parse_csv_with_headers(path) do
    headers = read_headers(path)

    path
    |> File.stream!()
    |> NimbleCSV.RFC4180.parse_stream(transformers: [NimbleCSV.RowSplitter])
    |> Stream.map(fn row -> Enum.zip(headers, row) |> Map.new() end)
  end
end
