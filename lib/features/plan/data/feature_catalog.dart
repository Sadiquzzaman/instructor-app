import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:instructor_app/core/api/api_exception.dart';
import 'package:instructor_app/core/api/api_client.dart';
import 'package:instructor_app/core/api/api_providers.dart';

/// One plan feature from `GET /subscriptions/feature-catalog`.
@immutable
class CatalogFeature {
  const CatalogFeature({
    required this.key,
    required this.group,
    required this.label,
    this.description,
  });

  final String key;
  final String group;

  /// The API's English name, used when the messages do not know [key].
  final String label;
  final String? description;

  /// Null when the item has no key.
  static CatalogFeature? fromJson(Object? json) {
    if (json is! Map) return null;
    final key = json['key'];
    if (key is! String || key.isEmpty) return null;
    final group = json['group'];
    final label = json['label'];
    final description = json['description'];
    return CatalogFeature(
      key: key,
      group: group is String && group.isNotEmpty ? group : '',
      label: label is String && label.isNotEmpty ? label : key,
      description: description is String && description.isNotEmpty
          ? description
          : null,
    );
  }
}

/// Where the workspace's latest request for a feature stands
/// (`GET /me/feature-requests`, tes-taker #373).
enum FeatureRequestStatus {
  pending,
  rejected,

  /// Granted, closed without switching it on, or a status this app does not
  /// know: nothing to show (the plan says whether the feature is on).
  none,
}

/// The workspace's latest request for one feature.
@immutable
class FeatureRequest {
  const FeatureRequest({
    required this.featureKey,
    required this.status,
    this.reason,
  });

  final String featureKey;
  final FeatureRequestStatus status;

  /// Why it was rejected (`decision_note`), when the platform gave one.
  final String? reason;

  static FeatureRequest? fromJson(Object? json) {
    if (json is! Map) return null;
    final key = json['feature_key'];
    if (key is! String || key.isEmpty) return null;
    final note = json['decision_note'];
    return FeatureRequest(
      featureKey: key,
      status: switch (json['status']) {
        'PENDING' => FeatureRequestStatus.pending,
        'REJECTED' => FeatureRequestStatus.rejected,
        _ => FeatureRequestStatus.none,
      },
      reason: note is String && note.trim().isNotEmpty ? note.trim() : null,
    );
  }
}

/// The catalog's features grouped in the API's order (the web's MoreFeatures).
List<(String group, List<CatalogFeature> features)> groupFeatures(
  List<CatalogFeature> features,
) {
  final byGroup = <String, List<CatalogFeature>>{};
  for (final f in features) {
    (byGroup[f.group] ??= []).add(f);
  }
  return [for (final MapEntry(:key, :value) in byGroup.entries) (key, value)];
}

/// The plan features and "Request this feature" (FND-08).
class FeatureCatalogRepository {
  FeatureCatalogRepository(this._api);

  final ApiClient _api;

  Future<List<CatalogFeature>> catalog() async {
    final r = await _api.get('/subscriptions/feature-catalog');
    final payload = r.payload;
    final list = payload is Map ? payload['features'] : null;
    return [
      if (list is List)
        for (final item in list) ?CatalogFeature.fromJson(item),
    ];
  }

  /// The workspace's latest request per feature, by feature key. Only owners
  /// and admins may ask; anyone else (403 FEATURE_REQUEST_NOT_ALLOWED) has
  /// none to show.
  Future<Map<String, FeatureRequest>> mine() async {
    final Object? payload;
    try {
      payload = (await _api.get('/me/feature-requests')).payload;
    } on ApiException catch (e) {
      if (e.code == 'FEATURE_REQUEST_NOT_ALLOWED') return const {};
      rethrow;
    }
    final requests = [
      if (payload is List)
        for (final item in payload) ?FeatureRequest.fromJson(item),
    ];
    return {for (final r in requests) r.featureKey: r};
  }

  /// Asks the platform for [featureKey] in the current workspace. Asking
  /// again while a request is open is fine: the server keeps the first.
  Future<void> request(String featureKey, {String? note}) async {
    final trimmed = note?.trim() ?? '';
    await _api.post(
      '/me/feature-requests',
      data: {
        'feature_key': featureKey,
        if (trimmed.isNotEmpty) 'note': trimmed,
      },
    );
  }
}

final featureCatalogRepositoryProvider = Provider<FeatureCatalogRepository>(
  (ref) => FeatureCatalogRepository(ref.watch(apiClientProvider)),
);

/// The feature catalog; the same for every workspace.
final featureCatalogProvider = FutureProvider.autoDispose<List<CatalogFeature>>(
  (ref) => ref.watch(featureCatalogRepositoryProvider).catalog(),
  retry: (retryCount, error) => null,
);

/// The workspace's own feature requests. A failure leaves the page usable:
/// the screen then shows every locked feature as "Request".
final myFeatureRequestsProvider =
    FutureProvider.autoDispose<Map<String, FeatureRequest>>((ref) {
      ref.watch(workspaceKeyProvider);
      return ref.watch(featureCatalogRepositoryProvider).mine();
    }, retry: (retryCount, error) => null);
