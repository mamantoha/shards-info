class DeleteUsersWithoutRepositories < PeriodicJobWithErrorHandler
  run_every 1.day

  def perform
    User
      .query
      .sync_enabled
      .where.not { id.in?(Repository.query.select(:user_id)) }
      .delete_all
  end
end
