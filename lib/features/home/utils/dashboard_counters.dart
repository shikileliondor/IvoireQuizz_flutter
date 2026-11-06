int totalCampaignStars(dynamic payload) {
  if (payload is List) {
    return payload.fold<int>(0, (sum, item) => sum + totalCampaignStars(item));
  }
  if (payload is! Map) return 0;

  final type = payload['type']?.toString().toLowerCase();
  final isLeafProgress = payload['id'] != null &&
      payload.containsKey('stars') &&
      !payload.containsKey('regions') &&
      !payload.containsKey('cities') &&
      !payload.containsKey('levels');
  final isLevel = payload['level_id'] != null ||
      type == 'level' ||
      (type == null && isLeafProgress);
  if (isLevel) return _stars(payload['stars']);

  var total = 0;
  for (final entry in payload.entries) {
    if (entry.key.toString() == 'stars') continue;
    total += totalCampaignStars(entry.value);
  }
  return total;
}

int _stars(dynamic value) {
  final parsed =
      value is num ? value.toInt() : int.tryParse(value?.toString() ?? '') ?? 0;
  return parsed.clamp(0, 3);
}
