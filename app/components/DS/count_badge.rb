class DS::CountBadge < DesignSystemComponent
  # Small unread / to-review count pinned to the corner of a nav icon. Inverse
  # colors because DS::Pill's filled neutral tone is not theme-swapped and
  # disappears on dark nav surfaces. Counts above `max` read "9+". The number
  # is decorative (aria-hidden): the caller names the count for screen readers
  # next to it, or the link it sits in carries an aria-label.
  #
  #   <%= render DS::CountBadge.new(count: 3, class: "absolute top-1 right-1") %>
  def initialize(count:, max: 9, **opts)
    @count = count.to_i
    @max = max
    @opts = opts
  end

  def render?
    @count.positive?
  end

  def label
    @count > @max ? "#{@max}+" : @count.to_s
  end

  erb_template <<~ERB
    <%= content_tag :span, label,
          class: class_names("min-w-4 h-4 px-1 rounded-full bg-inverse text-inverse text-[10px] font-medium flex items-center justify-center pointer-events-none", @opts[:class]),
          aria: { hidden: true },
          **@opts.except(:class) %>
  ERB
end
