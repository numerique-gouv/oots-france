# Where a development sign-in link leads, read from its `to` parameter: a path
# of the space the link opens, or the root of that space. Bounded to the space
# rather than to the application, so that neither another site nor a page the
# session does not open can be reached through it.
class DevelopmentDestination
  # What would lead a browser out of the path it reads: `//` and `\` open
  # another host, a `..` segment, percent-encoded or not, climbs out of the space.
  ESCAPE = %r{//|\\|\.\.|%2e}i

  def initialize(requested, root:)
    @requested = requested.to_s
    @root = root
  end

  def path = within_space? ? @requested : @root

  private

  def within_space?
    return false if @requested.match?(ESCAPE)

    @requested == @root || @requested.start_with?("#{@root}/", "#{@root}?")
  end
end
