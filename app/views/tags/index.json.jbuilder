json.array! @categories.flat_map { |category| @tags_by_category[category.id] || [] }, partial: "tags/tag", as: :tag
