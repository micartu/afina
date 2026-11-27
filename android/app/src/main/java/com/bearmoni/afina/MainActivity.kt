package com.bearmoni.afina

import android.content.Context
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.bearmoni.afina.data.local.LanguagePreferences
import com.bearmoni.afina.ui.login.LoginEffect
import com.bearmoni.afina.ui.login.LoginScreen
import com.bearmoni.afina.ui.login.LoginViewModel
import com.bearmoni.afina.ui.root.RootAction
import com.bearmoni.afina.ui.root.RootViewModel
import com.bearmoni.afina.ui.tabbar.AfinaNavigator
import com.bearmoni.afina.ui.tabbar.AfinaShell
import com.bearmoni.afina.ui.theme.AfinaTheme

/**
 * The single activity. Its content is the port of `AfinaApp` + `RootView`:
 * a login screen until a session exists, the tab bar afterwards, and the
 * re-login sheet when the stored session was rejected.
 */
class MainActivity : ComponentActivity() {
    /**
     * Applies the language pick from the Statistics tab before any resource is
     * resolved: `getString` in the screens and `stringResource` in Compose both
     * read from this wrapped context.
     */
    override fun attachBaseContext(newBase: Context) {
        val preferences = LanguagePreferences(
            newBase.getSharedPreferences("afina", Context.MODE_PRIVATE)
        )
        super.attachBaseContext(preferences.wrap(newBase))
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val component = (application as AfinaApplication).component
        setContent {
            AfinaTheme {
                Surface(modifier = Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
                    AfinaRoot(component)
                }
            }
        }
    }
}

@Composable
private fun AfinaRoot(component: com.bearmoni.afina.data.AppComponent) {
    val rootViewModel: RootViewModel = viewModel(factory = RootViewModel.factory(component.authService))
    val state by rootViewModel.state.collectAsStateWithLifecycle()
    val navigator = remember { AfinaNavigator() }

    LaunchedEffect(Unit) { rootViewModel.send(RootAction.Appeared) }

    when {
        state.isRestoring -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            CircularProgressIndicator()
        }

        !state.isLoggedIn && state.requiresLogin -> LoginRoute(
            component = component,
            onLoggedIn = { rootViewModel.send(RootAction.LoggedIn) }
        )

        !state.isLoggedIn -> Box(Modifier.fillMaxSize()) {
            // the re-login sheet floats above the cached data
            AfinaShell(
                component = component,
                navigator = navigator,
                onLogout = { rootViewModel.send(RootAction.Logout) }
            )
            Surface(
                modifier = Modifier.fillMaxSize(),
                color = MaterialTheme.colorScheme.background
            ) {
                LoginRoute(
                    component = component,
                    onLoggedIn = { rootViewModel.send(RootAction.LoggedIn) },
                    onCancel = { rootViewModel.send(RootAction.CancelLogin) }
                )
            }
        }

        else -> AfinaShell(
            component = component,
            navigator = navigator,
            onLogout = { rootViewModel.send(RootAction.Logout) }
        )
    }
}

@Composable
private fun LoginRoute(
    component: com.bearmoni.afina.data.AppComponent,
    onLoggedIn: () -> Unit,
    onCancel: (() -> Unit)? = null
) {
    val context = androidx.compose.ui.platform.LocalContext.current
    val viewModel: LoginViewModel = viewModel(
        factory = LoginViewModel.factory(
            component.authService,
            com.bearmoni.afina.ui.common.Strings.of(context)
        )
    )
    val state by viewModel.state.collectAsStateWithLifecycle()

    LaunchedEffect(viewModel) {
        viewModel.effects.collect { effect ->
            when (effect) {
                LoginEffect.LoggedIn -> onLoggedIn()
                LoginEffect.Cancelled -> onCancel?.invoke()
            }
        }
    }

    LoginScreen(state = state, onAction = viewModel::send, onCancel = onCancel)
}
