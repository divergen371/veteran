import Config

config :veteran,
  ecto_repos: [Veteran.Repo],
  start_repo: false

config :veteran, Veteran.Repo,
  types: Veteran.PostgrexTypes,
  migration_default_prefix: "app",
  migration_timestamps: [type: :utc_datetime_usec]
