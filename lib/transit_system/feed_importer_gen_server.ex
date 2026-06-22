# defmodule TransitSystem.FeedImporterGenServer do
#   use GenServer
#   require Logger

#   @max_retries 3
#   @base_retry_delay 60_000

#   #server will try to complete query three times,
#   #max duration for this operation is 60s

#   @impl true
#   def init(_opts) do
#     schedule_import()
#     {:ok, %{retry_count: 0}}
#   end

#   @impl true
#   def handle_info(:import_feed, state) do
#     Logger.info("Starting gtfs feed import...")

#     case TransitSystem.GtfsImporter.import_from_url() do

#     end
#   end
# end
