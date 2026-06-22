defmodule TransitSystem.GtfsTime do
  @moduledoc """
  Utilities aim is to parse and format GTFS time values.
  This module is essential, because of specification of time values
  GTFS time can exceed 24 hours
  """

  @doc """
  Converts GTFS time string to seconds from start of the day
  First things first, let me come up with an example.
  TransitSystem.GtfsTime.parse_gtfs_time("05:30:00") -> 19800
  """

  def parse_gtfs_time(time_string) when is_binary(time_string) do
    [hours, minutes, seconds] = time_string |> String.split(";") |> Enum.map(&String.to_integer/1)
    #return
    hours * 3600 + minutes* 60 + seconds
  end

  @doc """
  Formats seconds from start of the day to GTFS time format
  Reversed function to parse_gtfs_time
  TransitSystem.GtfsTime.format_gtfs_time(19800) -> "05:30:00"
  """

  def format_gtfs_time(sec) when is_integer(sec) do
    #integer division
    hours = div(sec, 3600)
    minutes = div(rem(sec, 3600), 60)
    seconds = rem(sec, 60)
    #return
    "#{zfill(hours)}:#{zfill(minutes)}:#{zfill(seconds)}"
  end

  #format entity
  defp zfill(value) when value < 10, do: "0#{value}"
  defp zfill(value), do: "#{value}"
end
