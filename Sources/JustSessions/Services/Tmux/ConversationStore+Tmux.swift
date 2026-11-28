import Foundation

/// A tab runs its CLI inside tmux when the host has it, this Mac included, so a closed tab, a dropped connection,
/// or a quit app leaves the CLI running. Reopening the session reattaches; ending it from here stops the tmux
/// session too.
extension ConversationStore {
    /// Resuming uses the session's own name, so it reattaches to a CLI still running there.
    func tmuxSessionName(forLaunching conversation: Conversation, action: ConversationAction) -> String {
        action == .resume
            ? TmuxSessionName.forConversation(conversation)
            : TmuxSessionName.unique(for: conversation.provider)
    }

    /// Whether the session's CLI still runs in tmux on its host, as of the host's last refresh.
    func isRunningInTmux(_ conversation: Conversation) -> Bool {
        tmuxSessionNamesByHost[conversation.host]?.contains(TmuxSessionName.forConversation(conversation)) == true
    }

    /// Nothing is published when the names haven't changed, as after most refreshes (PERF-05).
    func setTmuxSessionNames(_ names: Set<String>, on host: SessionHost) {
        guard hosts.contains(host), tmuxSessionNamesByHost[host] != names else { return }
        let previous = tmuxSessionNamesByHost[host] ?? []
        tmuxSessionNamesByHost[host] = names
        cliActivityTopologyVersion &+= 1
        if let sshHost = host.sshDestination, isDisconnected(sshHost) { return }
        for name in previous.subtracting(names) {
            guard let session = TmuxSessionName.session(named: name) else { continue }
            let id = Conversation.id(provider: session.provider, sessionID: session.sessionID, host: host)
            // A tab still attached to this conversation can report its own end. Its tmux name can transiently
            // differ from the listing during an asynchronous rename.
            guard !terminalSessions.contains(where: { $0.isRunning && $0.conversation?.id == id }),
                  runningTerminalsInOtherWindows[id] == nil else { continue }
            forgetAttentionForEndedCLI(.detachedTmux(conversationID: id))
        }
    }

    /// A new session's or branch's tab started under a temporary name; once its session is known, it takes the
    /// session's own name, so resuming that session later reattaches to it. A tab that followed its CLI to another
    /// session, as after `/clear`, takes that session's name the same way.
    func adoptSessionTmuxName(for session: TerminalSession, remoteRunner: RemoteHostCommandRunner = RemoteHostCommandRunner()) {
        guard let currentName = session.tmuxSessionName, let conversation = session.conversation else { return }
        let sessionName = TmuxSessionName.forConversation(conversation)
        guard currentName != sessionName else { return }
        session.tmuxSessionName = sessionName
        switch session.host {
        case .thisMac:
            guard let tmuxServer = commandResolver.thisMacTmuxServer() else { return }
            tmuxCommandQueues.run(on: .thisMac) { tmuxServer.renameSession(from: currentName, to: sessionName) }
        case .ssh(let host):
            tmuxCommandQueues.run(on: session.host) {
                _ = remoteRunner.run(host, RemoteTmuxCommands.renameSessionCommand(from: currentName, to: sessionName, on: host), 30)
            }
        }
    }

    func endTmuxSession(named name: String, on host: SessionHost, remoteRunner: RemoteHostCommandRunner = RemoteHostCommandRunner()) {
        if let session = TmuxSessionName.session(named: name) {
            let id = Conversation.id(provider: session.provider, sessionID: session.sessionID, host: host)
            forgetAttentionForEndedCLI(.detachedTmux(conversationID: id))
        }
        tmuxSessionNamesByHost[host]?.remove(name)
        switch host {
        case .thisMac:
            thisMacTmuxPaneProcessIDs[name] = nil
            guard let tmuxServer = commandResolver.thisMacTmuxServer() else { return }
            tmuxCommandQueues.run(on: .thisMac) { tmuxServer.killSession(named: name) }
        case .ssh(let destination):
            tmuxCommandQueues.run(on: host) {
                _ = remoteRunner.run(destination, RemoteTmuxCommands.killSessionCommand(name, on: destination), 30)
            }
        }
    }

    /// Closes the tab. With `endingTmuxSession`, the tmux session its CLI runs in stops too; without it, the CLI
    /// keeps running and resuming reattaches.
    func closeTerminal(_ id: UUID, endingTmuxSession: Bool) {
        guard let session = terminalSessions.first(where: { $0.id == id }) else { return }
        let host = session.host
        let tmuxName = session.tmuxSessionName
        let paneProcessID = session.tmuxPaneProcessID
        let canKeepCLIRunning = session.canKeepCLIRunningAfterClose
        if endingTmuxSession, tmuxName != nil { forgetAttentionForEndedCLI(session.attentionSource) }
        closeTerminal(id)
        guard let tmuxName else { return }
        if endingTmuxSession {
            endTmuxSession(named: tmuxName, on: host)
        } else if canKeepCLIRunning {
            tmuxSessionNamesByHost[host, default: []].insert(tmuxName)
            // Lets the CLI activity sync tell when the CLI ends, before the next refresh.
            if host == .thisMac, let paneProcessID { thisMacTmuxPaneProcessIDs[tmuxName] = paneProcessID }
        }
    }
}
