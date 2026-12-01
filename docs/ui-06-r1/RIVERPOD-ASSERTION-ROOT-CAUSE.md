# Catalogue overlay assertion

## Reproduced on UI-06

The exact `c7b4caa9e3fd4557da1331ad84795a5c58304d54` production tree reproduced the exception on the iPhone 17 simulator with the app foregrounded. A harness-only error callback recorded the original stack and forwarded the error to Flutter's test handler. The first learner opened Learn → Choose class and subject → Class 6 → English → the demo subject. Changing class and medium caused no recorded assertion. The subject tap committed the selection and popped the picker. The exception was `setState() or markNeedsBuild() called during build`. Flutter named `UncontrolledProviderScope` as the widget being dirtied and `_OverlayEntryWidget` as the widget then building.

The app uses the default opaque picker route over the mounted Learn route. Flutter re-enables the covered route's ticker mode as the picker exits. Riverpod 3.4.3 treats that mode change as a request to resume the Learn consumer's subscriptions synchronously. The production graph has two edges from the invalidated active book. `currentOutlineProvider` watches both `activeBookProvider` and `bookOutlineProvider`, which also watches `activeBookProvider.future`. In a diagnostic copy of 3.4.3, the actual resume flushed the active book and notified both the future-dependent outline and the presentation join. The direct dependency callback invalidated the join, and the scheduler attempted to dirty the ancestor scope while the overlay was still building. No provider write occurred in the ordinary picker build method. The triggering application event was its validated subject selection, before any PDF activity. The captured stack contains no background or expired-widget callback on this path.

| Frame sequence | Actual operation |
| --- | --- |
| Pointer callback | Validate chosen subject against the current catalogue, update the selection and pop the route |
| Route overlay build | `_TickerModeState.didUpdateWidget` enables the returning Learn subtree |
| Synchronous provider work | `ConsumerStatefulElement._updateTickerMode` calls `ProviderSubscriptionImpl.resume` and flushes the dirty graph |
| Refresh request during build | `Ref.watch` invalidates a dependent, then `ProviderScheduler._scheduleRefreshTask` calls `UncontrolledProviderScope.scheduleRefresh` |
| Failure | Flutter rejects the ancestor `setState` while the overlay descendant is building |

The stack and graph match Riverpod's documented diamond-dependency issue in 3.4.3. [Upstream issue](https://github.com/rrousselGit/riverpod/issues/4882)

## Correction

The project now locks `flutter_riverpod` and `riverpod` to the resolved 3.5.0 release. The lockfile changes those two packages. The package fix scopes the synchronous resume/flush transaction and queues its resulting refresh scheduling in a microtask after that transaction. It retains Riverpod's dependency invalidation and Flutter safety checks. The catalogue commit remains synchronous in the user's selection callback, identity and revision checks still run before the outline is available, and the app introduces no post-frame workaround. [Upstream fix](https://github.com/rrousselGit/riverpod/pull/4884) · [Published changelog](https://pub.dev/packages/riverpod/changelog#350---2026-11-06)

## Regression

`catalogue_overlay_lifecycle_test.dart` uses the real app, router, catalogue controller, offline-capable repository and account-bound Dio client with fake auth and a fixture HTTP adapter. It advances the existing Flutter route transition under a controlled test clock, checks for uncaught errors and requires the selected book, exact class/medium/edition query and retained book after indexed tab navigation. With the test copied to the exact UI-06 archive it failed with the original assertion and exit 1. With the 3.5.0 lock it passed with exit 0. A second disposable copy logged provider dependencies without altering production behavior.

[Catalogue regression](../../apps/mobile/test/features/catalogue_overlay_lifecycle_test.dart) · [Native assertion stack](evidence/ui06-original-native.log) · [Exact-baseline widget failure](evidence/catalogue-exact-base.log) · [Diagnostic dependency trace](evidence/catalogue-provider-probe.log) · [Passing result](evidence/catalogue-fixed.log)
