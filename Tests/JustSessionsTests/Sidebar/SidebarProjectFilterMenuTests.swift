import Testing
@testable import JustSessions

@MainActor
struct SidebarProjectFilterMenuTests {
    @Test func defaultAllTimeAllToolsAndShowArchivedIsNotActiveFiltering() {
        #expect(SidebarProjectFilterMenu.defaultRecencyFilter == .all)
        #expect(SidebarProjectFilterMenu.defaultProviderFilter == .all)
        #expect(SidebarProjectFilterMenu.defaultStatusFilter == .all)
        #expect(SidebarProjectFilterMenu.defaultArchiveFilter == .showArchived)

        #expect(!SidebarProjectFilterMenu.isFiltering(
            recencyFilter: .all,
            providerFilter: .all,
            statusFilter: .all,
            archiveFilter: .showArchived
        ))
        #expect(!SidebarProjectFilterMenu.hasNonProviderFilter(
            recencyFilter: .all,
            statusFilter: .all,
            archiveFilter: .showArchived
        ))
    }

    @Test func deviatingFromAnyDefaultCountsAsActiveFiltering() {
        #expect(SidebarProjectFilterMenu.isFiltering(
            recencyFilter: .recent, providerFilter: .all, statusFilter: .all, archiveFilter: .showArchived
        ))
        #expect(SidebarProjectFilterMenu.isFiltering(
            recencyFilter: .all, providerFilter: .only(.claude), statusFilter: .all, archiveFilter: .showArchived
        ))
        #expect(SidebarProjectFilterMenu.isFiltering(
            recencyFilter: .all, providerFilter: .all, statusFilter: .running, archiveFilter: .showArchived
        ))
        #expect(SidebarProjectFilterMenu.isFiltering(
            recencyFilter: .all, providerFilter: .all, statusFilter: .all, archiveFilter: .hideArchived
        ))
    }

    @Test func secondaryFilterDotStaysOffWhenOnlyToolFilterIsActive() {
        #expect(!SidebarProjectFilterMenu.hasNonProviderFilter(
            recencyFilter: .all, statusFilter: .all, archiveFilter: .showArchived
        ))
        #expect(SidebarProjectFilterMenu.hasNonProviderFilter(
            recencyFilter: .recent, statusFilter: .all, archiveFilter: .showArchived
        ))
        #expect(SidebarProjectFilterMenu.hasNonProviderFilter(
            recencyFilter: .all, statusFilter: .waitingForYou, archiveFilter: .showArchived
        ))
        #expect(SidebarProjectFilterMenu.hasNonProviderFilter(
            recencyFilter: .all, statusFilter: .all, archiveFilter: .hideArchived
        ))
    }
}
