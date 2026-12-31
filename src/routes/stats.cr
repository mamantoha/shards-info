STATS_CACHE_KEYS = {
  created_at:                  "stats:created_at",
  last_activity_at:            "stats:last_activity_at_json",
  repositories_growth:         "stats:repositories_growth",
  direct_dependencies:         "stats:direct_dependencies",
  reverse_dependencies:        "stats:reverse_dependencies",
  user_repositories_count:     "stats:user_repositories_count",
  repositories_provider_count: "stats:repositories_provider_count",
  users_provider_count:        "stats:users_provider_count",
}

router = Kemal::Router.new

router.namespace "/stats" do
  expires_in = 2.hours

  before do |env|
    if env.request.headers["X-Requested-With"]? != "XMLHttpRequest"
      halt env.status(403).text("Forbidden: Access via XHR only.")
    end

    env.response.content_type = "application/json"
  end

  get "/created_at" do
    CACHE.fetch(STATS_CACHE_KEYS[:created_at], expires_in: expires_in) do
      Repository
        .query
        .group_by("year_month")
        .order_by("year_month", :asc)
        .pluck(
          "date_trunc('month', created_at)::date AS year_month": Time,
          "COUNT(*) AS count": Int64
        )
        .each_with_object({} of String => Int64) do |(year_month, count), hsh|
          hsh[year_month.to_s("%Y-%m")] = count
        end
        .to_json
    end
  end

  get "/last_activity_at" do
    CACHE.fetch(STATS_CACHE_KEYS[:last_activity_at], expires_in: expires_in) do
      Repository
        .query
        .group_by("year_month")
        .order_by("year_month", :asc)
        .pluck(
          "date_trunc('month', last_activity_at)::date AS year_month": Time,
          "COUNT(*) AS count": Int64
        )
        .each_with_object({} of String => Int64) do |(year_month, count), hsh|
          hsh[year_month.to_s("%Y-%m")] = count
        end
        .to_json
    end
  end

  get "/repositories_growth" do
    # Calculates the cumulative count of repositories created before and on each year-month date,
    # including months with no repositories
    CACHE.fetch(STATS_CACHE_KEYS[:repositories_growth], expires_in: expires_in) do
      hsh = {} of String => Int64

      # https://github.com/crystal-lang/crystal was created on November 27, 2012
      date_start = "2012-11-01"

      month_series = Lustra::SQL.select(<<-SQL
        generate_series(
          '#{date_start}'::date,
          (SELECT date_trunc('month', MAX(created_at)) FROM repositories),
          '1 month'::interval
        )::date AS year_month
        SQL
      )

      Lustra::SQL
        .select({
          cumulative_count: "(SELECT COUNT(*) FROM repositories WHERE date_trunc('month', created_at)::date <= ms.year_month)",
          year_month:       "ms.year_month",
        })
        .with_cte({month_series: month_series})
        .from("month_series ms")
        .order_by("ms.year_month")
        .fetch do |attributes|
          hsh[attributes["year_month"].as(Time).to_s("%Y-%m")] = attributes["cumulative_count"].as(Int64)
        end

      hsh.to_json
    end
  end

  # Number of direct dependencies
  get "/direct_dependencies" do
    CACHE.fetch(STATS_CACHE_KEYS[:direct_dependencies], expires_in: expires_in) do
      hsh = {} of Int64 => Int64

      repository_dependency_counts = Lustra::SQL
        .select({dependency_count: "COUNT(relationships.id)"})
        .from(:repositories)
        .left_join(:relationships) { repositories.id == relationships.master_id }
        .group_by("repositories.id")

      Lustra::SQL
        .select(
          "dependency_count",
          "COUNT(*) AS repository_count"
        )
        .from({repo_dependency_count: repository_dependency_counts})
        .group_by("dependency_count")
        .order_by("dependency_count", :asc)
        .fetch do |attributes|
          hsh[attributes["dependency_count"].as(Int64)] = attributes["repository_count"].as(Int64)
        end

      hsh.to_json
    end
  end

  # Number of transitive reverse dependencies
  get "/reverse_dependencies" do
    CACHE.fetch(STATS_CACHE_KEYS[:reverse_dependencies], expires_in: expires_in) do
      hsh = {} of String => Int64

      select_dependency_range = <<-SQL
        CASE
          WHEN dependency_count BETWEEN 1 AND 29 THEN dependency_count::text
          WHEN dependency_count BETWEEN 30 AND 100 THEN CONCAT((dependency_count / 10) * 10, '-', (dependency_count / 10) * 10 + 9)
          ELSE CONCAT((dependency_count / 100) * 100, '-', (dependency_count / 100) * 100 + 99)
        END AS dependency_range
        SQL

      repository_dependency_counts = Lustra::SQL
        .select({dependency_count: "COUNT(relationships.id)"})
        .from(:repositories)
        .left_join(:relationships) { repositories.id == relationships.dependency_id }
        .group_by("repositories.id")

      Lustra::SQL
        .select(
          select_dependency_range,
          "COUNT(*) AS repository_count"
        )
        .from({repo_dependency_count: repository_dependency_counts})
        .group_by("dependency_range")
        .order_by("MIN(dependency_count)")
        .where("dependency_count > 0")
        .fetch do |attributes|
          hsh[attributes["dependency_range"].as(String)] = attributes["repository_count"].as(Int64)
        end

      hsh.to_json
    end
  end

  get "/user_repositories_count" do
    CACHE.fetch(STATS_CACHE_KEYS[:user_repositories_count], expires_in: expires_in) do
      hsh = {} of Int64 => Int64

      user_repository_counts = Lustra::SQL
        .select({repo_count: "COUNT(*)"})
        .from(:repositories)
        .group_by("user_id")

      Lustra::SQL
        .select(
          "repo_count",
          "COUNT(*) AS user_count"
        )
        .from({user_repos: user_repository_counts})
        .group_by("repo_count")
        .order_by("repo_count")
        .fetch do |attributes|
          hsh[attributes["repo_count"].as(Int64)] = attributes["user_count"].as(Int64)
        end

      hsh.to_json
    end
  end

  get "/repositories_provider_count" do
    CACHE.fetch(STATS_CACHE_KEYS[:repositories_provider_count], expires_in: expires_in) do
      Repository
        .query
        .group_by("provider")
        .order_by(count: :desc)
        .pluck(provider: String, "COUNT(*) AS count": Int64)
        .each_with_object({} of String => Int64) do |(provider, count), hsh|
          hsh[provider] = count
        end
        .to_json
    end
  end

  get "/users_provider_count" do
    CACHE.fetch(STATS_CACHE_KEYS[:users_provider_count], expires_in: expires_in) do
      User
        .query
        .group_by("provider")
        .order_by(count: :desc)
        .pluck(provider: String, "COUNT(*) AS count": Int64)
        .each_with_object({} of String => Int64) do |(provider, count), hsh|
          hsh[provider] = count
        end
        .to_json
    end
  end
end

mount router
