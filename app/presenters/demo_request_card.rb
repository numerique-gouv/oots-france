# One request card of the demonstration's documents page: its requirement,
# whether the operator added it, and the exchanges it opened, which the loader
# hands the card to resume on.
DemoRequestCard = Data.define(:requirement_uuid, :requirement_id, :added, :exchanges)
