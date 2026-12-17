class CountBadgeComponentPreview < ViewComponent::Preview
  # @param count number
  def default(count: 3)
    render DS::CountBadge.new(count: count)
  end

  def capped
    render DS::CountBadge.new(count: 27)
  end
end
