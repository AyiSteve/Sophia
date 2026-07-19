/// Purpose: The web search server-tool spec, letting Sophie look up current
/// info on the live web (weather, news, prices, schedules, facts beyond her
/// training). Anthropic runs the search server-side and returns cited results —
/// no Google API key or scraping needed.
/// Responsibilities: declare the tool contract; execution happens on Anthropic's
/// side (the app never runs it locally).
/// Dependencies: none (plain data).
library;

/// Builds the `web_search` server tool. [timezone] localizes results (helpful
/// for weather / "near me" queries); pass the device IANA timezone when known.
Map<String, dynamic> webSearchTool({
  String? timezone,
  String? city,
  String? region,
  String? country,
}) {
  final loc = <String, dynamic>{
    if (city != null && city.isNotEmpty) 'city': city,
    if (region != null && region.isNotEmpty) 'region': region,
    if (country != null && country.isNotEmpty) 'country': country,
    if (timezone != null && timezone.isNotEmpty) 'timezone': timezone,
  };
  return {
    'type': 'web_search_20250305',
    'name': 'web_search',
    'max_uses': 5,
    if (loc.isNotEmpty) 'user_location': {'type': 'approximate', ...loc},
  };
}

/// Builds the `web_fetch` server tool, which reads the full content of a
/// specific URL that appears in the conversation (articles, guides, PDFs) so
/// Sophie can summarize it. Note: it can't read JavaScript-only pages (e.g. a
/// TikTok/Instagram video), only their static content.
Map<String, dynamic> webFetchTool() => {
      'type': 'web_fetch_20250910',
      'name': 'web_fetch',
      'max_uses': 5,
      'citations': {'enabled': true},
    };
