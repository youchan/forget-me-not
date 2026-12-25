json.array!(@categories.flat_map { |category| (@tags_by_category[category.id] || []).map { |tag| [ category, tag ] } }) do |category, tag|
  json.extract! tag, :id, :name, :category_id
  json.category_name category.name
end
