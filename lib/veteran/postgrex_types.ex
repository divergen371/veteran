Postgrex.Types.define(
  Veteran.PostgrexTypes,
  Pgvector.extensions() ++ Ecto.Adapters.Postgres.extensions(),
  json: Jason
)
