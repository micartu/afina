package com.bearmoni.afina.ui.tabbar

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AccountBalanceWallet
import androidx.compose.material.icons.filled.BarChart
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.bearmoni.afina.R
import com.bearmoni.afina.data.AppComponent
import com.bearmoni.afina.ui.account.AccountEditorScreen
import com.bearmoni.afina.ui.account.AccountEditorViewModel
import com.bearmoni.afina.ui.account.AccountScreen
import com.bearmoni.afina.ui.account.AccountViewModel
import com.bearmoni.afina.ui.accounts.AccountsEffect
import com.bearmoni.afina.ui.accounts.AccountsScreen
import com.bearmoni.afina.ui.accounts.AccountsViewModel
import com.bearmoni.afina.ui.importing.ImportEffect
import com.bearmoni.afina.ui.importing.ImportReviewScreen
import com.bearmoni.afina.ui.importing.ImportViewModel
import com.bearmoni.afina.ui.reports.ReportsScreen
import com.bearmoni.afina.ui.reports.ReportsViewModel
import com.bearmoni.afina.ui.settings.SettingsAction
import com.bearmoni.afina.ui.settings.SettingsEffect
import com.bearmoni.afina.ui.settings.SettingsScreen
import com.bearmoni.afina.ui.settings.SettingsViewModel
import com.bearmoni.afina.ui.start.StartEffect
import com.bearmoni.afina.ui.start.StartScreen
import com.bearmoni.afina.ui.start.StartViewModel
import com.bearmoni.afina.ui.statistics.StatisticsEffect
import com.bearmoni.afina.ui.statistics.StatisticsScreen
import com.bearmoni.afina.ui.statistics.StatisticsViewModel
import com.bearmoni.afina.ui.transaction.TransactionEditorScreen
import com.bearmoni.afina.ui.transaction.TransactionEditorViewModel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

/** the tabs of `TabBarView`; the label is resolved through [titleRes] */
enum class AfinaTab(
    val titleRes: Int,
    val icon: ImageVector,
) {
    START(R.string.tab_start, Icons.Filled.Home),
    ACCOUNTS(R.string.tab_accounts, Icons.Filled.AccountBalanceWallet),
    STATISTICS(R.string.tab_statistics, Icons.Filled.BarChart),
    SETTINGS(R.string.tab_settings, Icons.Filled.Settings),
}

/** which account the editor is about; `null` means a new account */
data class AccountEditorRequest(
    val id: String,
    val account: com.bearmoni.afina.data.model.FinanceAccount?,
)

/** the statement the review screen shows and the account it is written to */
data class ImportReviewRequest(
    val provider: com.bearmoni.afina.data.importing.ImportProvider,
    val statement: com.bearmoni.afina.data.model.ParsedStatement,
    val account: com.bearmoni.afina.data.model.FinanceAccount,
)

/**
 * Navigation state of the app.
 *
 * iOS used a stack of coordinators with `NavigationPath` values; here one holder
 * keeps the selected tab, the pushed account route and the presented sheets.
 * The holder is remembered by `MainActivity` so a rotation does not lose it.
 */
class AfinaNavigator {
    private val _tab = MutableStateFlow(AfinaTab.START)
    val tab: StateFlow<AfinaTab> = _tab.asStateFlow()

    private val _accountRoute = MutableStateFlow<String?>(null)
    val accountRoute: StateFlow<String?> = _accountRoute.asStateFlow()

    private val _transactionEditor = MutableStateFlow<com.bearmoni.afina.ui.start.TransactionEditorContext?>(null)
    val transactionEditor: StateFlow<com.bearmoni.afina.ui.start.TransactionEditorContext?> =
        _transactionEditor.asStateFlow()

    private val _reportsOpen = MutableStateFlow(false)

    /** the reports screen pushed from the statistics tab */
    val reportsOpen: StateFlow<Boolean> = _reportsOpen.asStateFlow()

    private val _accountEditor = MutableStateFlow<AccountEditorRequest?>(null)
    val accountEditor: StateFlow<AccountEditorRequest?> = _accountEditor.asStateFlow()

    private val _importReview = MutableStateFlow<ImportReviewRequest?>(null)

    /** the review screen of a statement that was just read */
    val importReview: StateFlow<ImportReviewRequest?> = _importReview.asStateFlow()

    fun select(tab: AfinaTab) {
        _tab.value = tab
        _accountRoute.value = null
        _reportsOpen.value = false
    }

    fun openReports() {
        _reportsOpen.value = true
    }

    fun closeReports() {
        _reportsOpen.value = false
    }

    fun openAccount(id: String) {
        _accountRoute.value = id
    }

    fun closeAccount() {
        _accountRoute.value = null
    }

    fun openTransactionEditor(context: com.bearmoni.afina.ui.start.TransactionEditorContext) {
        _transactionEditor.value = context
    }

    fun closeTransactionEditor() {
        _transactionEditor.value = null
    }

    fun openAccountEditor(request: AccountEditorRequest) {
        _accountEditor.value = request
    }

    fun closeAccountEditor() {
        _accountEditor.value = null
    }

    fun openImportReview(request: ImportReviewRequest) {
        _importReview.value = request
    }

    fun closeImportReview() {
        _importReview.value = null
    }
}

/** Port of `TabBarView` and the four scene routers. */
@Composable
fun AfinaShell(
    component: AppComponent,
    navigator: AfinaNavigator,
    onLogout: () -> Unit = {},
) {
    val tab by navigator.tab.collectAsStateWithLifecycle()
    val accountId by navigator.accountRoute.collectAsStateWithLifecycle()
    val editor by navigator.transactionEditor.collectAsStateWithLifecycle()
    val accountEditor by navigator.accountEditor.collectAsStateWithLifecycle()
    val reportsOpen by navigator.reportsOpen.collectAsStateWithLifecycle()
    val importReview by navigator.importReview.collectAsStateWithLifecycle()

    Scaffold(
        bottomBar = {
            NavigationBar {
                for (item in AfinaTab.entries) {
                    NavigationBarItem(
                        selected = item == tab,
                        onClick = { navigator.select(item) },
                        icon = { Icon(item.icon, contentDescription = stringResource(item.titleRes)) },
                        label = { Text(stringResource(item.titleRes)) },
                        modifier = Modifier.testTag("tab.${item.name}"),
                    )
                }
            }
        },
    ) { padding ->
        Column(modifier = Modifier.fillMaxSize().padding(padding)) {
            val currentAccountId = accountId
            if (currentAccountId != null) {
                AccountRoute(
                    component = component,
                    navigator = navigator,
                    accountId = currentAccountId,
                )
            } else {
                when {
                    tab == AfinaTab.STATISTICS && reportsOpen -> ReportsRoute(component, navigator)
                    tab == AfinaTab.START -> StartRoute(component, navigator)
                    tab == AfinaTab.ACCOUNTS -> AccountsRoute(component, navigator)
                    tab == AfinaTab.STATISTICS -> StatisticsRoute(component, navigator)
                    else -> SettingsRoute(component, navigator, onLogout)
                }
            }
        }
    }

    // sheets ----------------------------------------------------------------

    val reviewRequest = importReview
    if (reviewRequest != null) {
        androidx.compose.material3.Surface(
            modifier = Modifier.fillMaxSize(),
            color = MaterialTheme.colorScheme.background,
        ) {
            val viewModel: ImportViewModel =
                viewModel(
                    key = "import-review",
                    factory =
                        ImportViewModel.factory(
                            cache = component.financeCache,
                            statement = reviewRequest.statement,
                            provider = reviewRequest.provider,
                            accountId = reviewRequest.account.id,
                        ),
                )
            ImportReviewScreen(viewModel = viewModel) { effect ->
                when (effect) {
                    ImportEffect.Dismiss -> navigator.closeImportReview()
                    is ImportEffect.Finished -> navigator.closeImportReview()
                }
            }
        }
    }

    val editorContext = editor
    if (editorContext != null) {
        androidx.compose.material3.Surface(
            modifier = Modifier.fillMaxSize(),
            color = MaterialTheme.colorScheme.background,
        ) {
            val viewModel: TransactionEditorViewModel =
                viewModel(
                    key = "editor-${editorContext.id}",
                    factory =
                        TransactionEditorViewModel.factory(
                            context = editorContext,
                            cache = component.financeCache,
                            remote = component.financeApiService,
                        ),
                )
            TransactionEditorScreen(viewModel = viewModel) { effect ->
                when (effect) {
                    com.bearmoni.afina.ui.transaction.TransactionEditorEffect.Dismiss -> {
                        navigator.closeTransactionEditor()
                    }

                    is com.bearmoni.afina.ui.transaction.TransactionEditorEffect.Failed -> {
                        navigator.closeTransactionEditor()
                    }
                }
            }
        }
    }

    val editorRequest = accountEditor
    if (editorRequest != null) {
        androidx.compose.material3.Surface(
            modifier = Modifier.fillMaxSize(),
            color = MaterialTheme.colorScheme.background,
        ) {
            val viewModel: AccountEditorViewModel =
                viewModel(
                    key = "account-editor-${editorRequest.id}",
                    factory =
                        AccountEditorViewModel.factory(
                            account = editorRequest.account,
                            cache = component.financeCache,
                            remote = component.financeApiService,
                        ),
                )
            AccountEditorScreen(viewModel = viewModel) { effect ->
                when (effect) {
                    com.bearmoni.afina.ui.account.AccountEditorEffect.Dismiss -> {
                        navigator.closeAccountEditor()
                    }

                    com.bearmoni.afina.ui.account.AccountEditorEffect.Deleted -> {
                        navigator.closeAccountEditor()
                        navigator.closeAccount()
                    }
                }
            }
        }
    }
}

@Composable
private fun StartRoute(
    component: AppComponent,
    navigator: AfinaNavigator,
) {
    val viewModel: StartViewModel = viewModel(factory = StartViewModel.factory(component.financeCache))
    StartScreen(viewModel = viewModel) { effect ->
        when (effect) {
            is StartEffect.OpenEditor -> navigator.openTransactionEditor(effect.context)
        }
    }
}

@Composable
private fun AccountsRoute(
    component: AppComponent,
    navigator: AfinaNavigator,
) {
    val viewModel: AccountsViewModel =
        viewModel(factory = AccountsViewModel.factory(component.financeCache))
    AccountsScreen(viewModel = viewModel) { effect ->
        when (effect) {
            is AccountsEffect.OpenAccount -> {
                navigator.openAccount(effect.account.id)
            }

            AccountsEffect.OpenAccountEditor -> {
                navigator.openAccountEditor(AccountEditorRequest(id = "new", account = null))
            }

            is AccountsEffect.OpenEditor -> {
                navigator.openTransactionEditor(effect.context)
            }
        }
    }
}

@Composable
private fun AccountRoute(
    component: AppComponent,
    navigator: AfinaNavigator,
    accountId: String,
) {
    val viewModel: AccountViewModel =
        viewModel(
            key = "account-$accountId",
            factory = AccountViewModel.factory(accountId = accountId, cache = component.financeCache),
        )
    AccountScreen(
        viewModel = viewModel,
        onBack = { navigator.closeAccount() },
    ) { effect ->
        when (effect) {
            is com.bearmoni.afina.ui.account.AccountEffect.OpenAccountEditor -> {
                navigator.openAccountEditor(
                    AccountEditorRequest(id = effect.account.id, account = effect.account),
                )
            }

            is com.bearmoni.afina.ui.account.AccountEffect.OpenEditor -> {
                navigator.openTransactionEditor(effect.context)
            }

            com.bearmoni.afina.ui.account.AccountEffect.Deleted -> {
                navigator.closeAccount()
            }
        }
    }
}

@Composable
private fun StatisticsRoute(
    component: AppComponent,
    navigator: AfinaNavigator,
) {
    val viewModel: StatisticsViewModel =
        viewModel(
            factory = StatisticsViewModel.factory(cache = component.financeCache),
        )
    StatisticsScreen(viewModel = viewModel) { effect ->
        when (effect) {
            StatisticsEffect.OpenReports -> navigator.openReports()
        }
    }
}

/** Port of the `reports` destination of `StatisticsCoordinator`. */
@Composable
private fun ReportsRoute(
    component: AppComponent,
    navigator: AfinaNavigator,
) {
    val strings =
        com.bearmoni.afina.ui.common.Strings.of(
            androidx.compose.ui.platform.LocalContext.current,
        )
    val viewModel: ReportsViewModel =
        viewModel(
            factory = ReportsViewModel.factory(cache = component.financeCache, strings = strings),
        )
    ReportsScreen(
        viewModel = viewModel,
        onBack = { navigator.closeReports() },
    )
}

/** Port of `SettingsCoordinator` + `SettingsView`. */
@Composable
private fun SettingsRoute(
    component: AppComponent,
    navigator: AfinaNavigator,
    onLogout: () -> Unit,
) {
    val context = androidx.compose.ui.platform.LocalContext.current
    val viewModel: SettingsViewModel =
        viewModel(
            factory =
                SettingsViewModel.factory(
                    sync = component.syncService,
                    preferences = component.syncPreferences,
                    auth = component.authService,
                    cache = component.financeCache,
                    purge = component.dataPurgeService,
                    strings =
                        com.bearmoni.afina.ui.common.Strings
                            .of(context),
                    openFile = { uri ->
                        com.bearmoni.afina.data.importing.PickedDocuments
                            .copyToCache(context, uri)
                    },
                ),
        )
    // the alert titles are read here: the buttons are built inside a lambda
    val cancelLabel = stringResource(R.string.common_cancel)
    val okLabel = stringResource(R.string.common_ok)
    val signOutLabel = stringResource(R.string.settings_sign_out)
    val deleteLocalLabel = stringResource(R.string.settings_delete_local_only)
    val deleteEverythingLabel = stringResource(R.string.settings_delete_everything)
    val alert =
        androidx.compose.runtime.remember {
            androidx.compose.runtime.mutableStateOf<com.bearmoni.afina.ui.common.AlertModel?>(null)
        }
    SettingsScreen(viewModel = viewModel, language = component.languagePreferences) { effect ->
        when (effect) {
            is SettingsEffect.ShowAlert -> {
                // the store marks the kind of the confirmation, so the button set
                // never depends on the alert text (iOS: CustomAlert)
                val cancel =
                    com.bearmoni.afina.ui.common.AlertButton(
                        title = cancelLabel,
                        role = com.bearmoni.afina.ui.common.AlertButtonRole.CANCEL,
                    )
                val destructive = { label: String, action: SettingsAction ->
                    com.bearmoni.afina.ui.common.AlertButton(
                        title = label,
                        role = com.bearmoni.afina.ui.common.AlertButtonRole.DESTRUCTIVE,
                        onClick = { viewModel.send(action) },
                    )
                }
                val buttons =
                    when (effect.kind) {
                        SettingsEffect.AlertKind.SIGN_OUT -> {
                            listOf(destructive(signOutLabel, SettingsAction.LogoutConfirmed), cancel)
                        }

                        // the user has to say what has to go: the cache keeps the server
                        // copy, the second choice wipes the server too and asks again
                        SettingsEffect.AlertKind.DELETE_DATA -> {
                            listOf(
                                destructive(deleteLocalLabel, SettingsAction.DeleteLocalConfirmed),
                                destructive(deleteEverythingLabel, SettingsAction.DeleteEverythingConfirmed),
                                cancel,
                            )
                        }

                        SettingsEffect.AlertKind.DELETE_EVERYTHING -> {
                            listOf(destructive(deleteEverythingLabel, SettingsAction.DeleteEverythingFinalConfirmed), cancel)
                        }

                        SettingsEffect.AlertKind.PLAIN -> {
                            listOf(
                                com.bearmoni.afina.ui.common.AlertButton(
                                    title = okLabel,
                                    role = com.bearmoni.afina.ui.common.AlertButtonRole.CANCEL,
                                ),
                            )
                        }
                    }
                alert.value =
                    com.bearmoni.afina.ui.common.AlertModel(
                        title = effect.title,
                        message = effect.message,
                        buttons = buttons,
                    )
            }

            SettingsEffect.Logout -> {
                // drop the session in the root; the cache stays on the device
                onLogout()
            }

            is SettingsEffect.OpenImportReview -> {
                // the statement is read next to the settings, so a file the parser
                // cannot read never reaches the review screen
                navigator.openImportReview(
                    ImportReviewRequest(
                        provider = effect.provider,
                        statement = effect.statement,
                        account = effect.account,
                    ),
                )
            }
        }
    }
    com.bearmoni.afina.ui.common
        .AlertHost(alert.value) { alert.value = null }
}