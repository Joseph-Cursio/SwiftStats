import PackagePlugin

/// A build-tool plugin no target applies.
@main
struct CouplingPlugin: BuildToolPlugin {
    /// No commands.
    func createBuildCommands(context: PluginContext, target: Target) async throws -> [Command] {
        PluginHelper(config: PluginConfig(name: target.name)).commands()
    }
}

/// The plugin's configuration.
struct PluginConfig {
    /// The target's name.
    let name: String
}

/// A helper naming the configuration.
struct PluginHelper {
    /// The configuration.
    let config: PluginConfig

    /// The commands.
    func commands() -> [Command] {
        []
    }
}
