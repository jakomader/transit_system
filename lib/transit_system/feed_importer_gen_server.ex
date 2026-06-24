defmodule TransitSystem.FeedImporterGenServer do
  use GenServer
  require Logger

  @max_retries 3
  @base_retry_delay 60_000

  def start_link(opts) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @impl true
  def init(_opts) do
    schedule_import()
    {:ok, %{retry_count: 0}}
  end

  @impl true
  def handle_info(:import_feed, state) do
    Logger.info("Starting gtfs feed import...")

    case TransitSystem.GtfsImporter.import_from_url() do
      {:ok, feed_version} ->
        Logger.info("Feed has been loaded successful. Current_version: #{feed_version.version}")
        schedule_import()
        {:noreply, %{state | retry_count: 0}}

      {:error, cause} ->
        Logger.error("feed import has failed due to #{cause}")
        schedule_retry(state)
    end
  end

  defp schedule_retry(state) do
    if state.retry_count < @max_retries do
      delay = @base_retry_delay * (state.retry_count + 1)
      Logger.info(
        "RETRYING TO IMPORT IN #{div(delay, 1000)}s (attempt #{state.retry_count}/#{@max_retries})"

      )
      Process.send_after(self(), :import_feed, delay)
      {:noreply, %{state | retry_count: state.retry_count + 1}}
    else
      Logger.error("max retries #{@max_retries} reached. We will retry on next import cycle")
      schedule_import()
      {:noreply, %{state | retry_count: 0}}
    end
  end

  defp schedule_import do
    Process.send_after(self(), :import_feed, 24 * 60 * 60 * 1000) #24h
  end
end
