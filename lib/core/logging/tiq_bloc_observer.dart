import 'package:flutter_bloc/flutter_bloc.dart';

import 'log.dart';

/// Logs Cubit/Bloc lifecycle and errors in one place.
class TiqBlocObserver extends BlocObserver {
  const TiqBlocObserver();

  @override
  void onCreate(BlocBase<dynamic> bloc) {
    super.onCreate(bloc);
    Log.d('Bloc', 'created ${bloc.runtimeType}');
  }

  @override
  void onError(BlocBase<dynamic> bloc, Object error, StackTrace stackTrace) {
    Log.e('Bloc', '${bloc.runtimeType} failed', error, stackTrace);
    super.onError(bloc, error, stackTrace);
  }

  @override
  void onClose(BlocBase<dynamic> bloc) {
    Log.d('Bloc', 'closed ${bloc.runtimeType}');
    super.onClose(bloc);
  }
}
