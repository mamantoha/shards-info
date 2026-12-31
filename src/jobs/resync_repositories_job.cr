class ResyncRepositoriesJob < PeriodicJobWithErrorHandler
  run_every 10.minutes

  def perform
    repositories =
      Repository
        .query
        .sync_enabled
        .order_by(synced_at: :asc)
        .order_by("repositories.id", :asc)
        .limit(50)

    repositories.each do |repository|
      FetchRepositoryJob.new(repository.id).enqueue
    end
  end
end
