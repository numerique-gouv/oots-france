# The DSFR pagination, which `dsfr-view-components` does not provide.
class PaginationComponent < ViewComponent::Base
  WINDOW = 2

  def initialize(current:, pages:, link:)
    @current = current
    @pages = pages
    @link = link
    super()
  end

  def render? = @pages > 1

  def numbers
    around = ((@current - WINDOW)..(@current + WINDOW)).to_a
    ([1, @pages] + around).uniq.grep(1..@pages).sort
  end

  def previous_page
    @current - 1 if @current > 1
  end

  def next_page
    @current + 1 if @current < @pages
  end

  def href(number) = @link.call(number)

  def current?(number) = number == @current

  def edge_link(label, page, direction)
    classes = "fr-pagination__link fr-pagination__link--#{direction} fr-pagination__link--lg-label"

    return tag.span(label, class: classes, 'aria-disabled': true) if page.nil?

    link_to(label, href(page), class: classes)
  end
end
