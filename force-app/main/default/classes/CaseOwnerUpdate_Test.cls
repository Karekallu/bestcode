/**
 * @description Test class for CaseOwnerUpdate_Batch and CaseOwnerUpdate_Scheduler.
 *
 * Coverage targets:
 *   - Batch happy path  : stale cases (no status change) are reassigned to uday.
 *   - Already-owned     : cases already owned by uday are skipped (no DML).
 *   - Active cases      : cases with a recent status change are NOT reassigned.
 *   - Owner not found   : batch aborts cleanly when the target user is missing.
 *   - Scheduler         : CronTrigger is registered correctly.
 */
@IsTest
private class CaseOwnerUpdate_Test {

    // ── Helpers ───────────────────────────────────────────────────────────────

    /**
     * Creates a lightweight active user with the target email.
     * Uses a standard profile to avoid custom profile dependencies.
     */
    private static User createTargetUser() {
        Profile stdProfile = [
            SELECT Id
            FROM   Profile
            WHERE  Name = 'Standard User'
            LIMIT  1
        ];

        User u = new User(
            FirstName          = 'Uday',
            LastName           = 'Test',
            Email              = 'uday19.fight@gmail.com',
            Username           = 'uday19.fight.' + UserInfo.getOrganizationId() + '@test.com',
            Alias              = 'uday',
            TimeZoneSidKey     = 'America/New_York',
            LocaleSidKey       = 'en_US',
            EmailEncodingKey   = 'UTF-8',
            LanguageLocaleKey  = 'en_US',
            ProfileId          = stdProfile.Id
        );
        insert u;
        return u;
    }

    /**
     * Backdates a Case's CreatedDate beyond the 10-day stale threshold.
     * Uses Test.setCreatedDate for governor-compliant date manipulation.
     */
    private static void backdateCase(Id caseId) {
        Test.setCreatedDate(caseId, Datetime.now().addDays(-11));
    }

    // ── Test: happy path ──────────────────────────────────────────────────────

    @IsTest
    static void testBatch_staleCasesAreReassigned() {

        User udayUser    = createTargetUser();
        User currentUser = [SELECT Id FROM User WHERE Id = :UserInfo.getUserId()];

        // Create a stale open Case owned by the running user (not uday).
        Case staleCase = new Case(
            Subject = 'Stale Case',
            Status  = 'New',
            OwnerId = currentUser.Id
        );
        insert staleCase;
        backdateCase(staleCase.Id);

        // No CaseHistory record for Status added → qualifies as stale.

        Test.startTest();
        Database.executeBatch(new CaseOwnerUpdate_Batch(), 200);
        Test.stopTest();

        Case updated = [SELECT OwnerId FROM Case WHERE Id = :staleCase.Id];
        System.assertEquals(
            udayUser.Id,
            updated.OwnerId,
            'Stale case should be reassigned to uday.'
        );
    }

    // ── Test: active case (recent status change) ──────────────────────────────

    @IsTest
    static void testBatch_activeCasesAreNotReassigned() {

        User udayUser    = createTargetUser();
        User currentUser = [SELECT Id FROM User WHERE Id = :UserInfo.getUserId()];

        Case activeCase = new Case(
            Subject = 'Active Case',
            Status  = 'New',
            OwnerId = currentUser.Id
        );
        insert activeCase;
        backdateCase(activeCase.Id);

        // Simulate a recent status change by inserting a CaseHistory record.
        // CaseHistory is not directly insertable; we update the Case Status instead,
        // which Salesforce will log automatically.
        activeCase.Status = 'Working';
        update activeCase;
        // This update creates a CaseHistory row with Field = 'Status'
        // and CreatedDate = now(), so the batch should exclude this case.

        Test.startTest();
        Database.executeBatch(new CaseOwnerUpdate_Batch(), 200);
        Test.stopTest();

        Case notUpdated = [SELECT OwnerId FROM Case WHERE Id = :activeCase.Id];
        System.assertNotEquals(
            udayUser.Id,
            notUpdated.OwnerId,
            'Case with a recent status change should NOT be reassigned.'
        );
    }

    // ── Test: already owned by uday ───────────────────────────────────────────

    @IsTest
    static void testBatch_alreadyOwnedCasesAreSkipped() {

        User udayUser = createTargetUser();

        System.runAs(udayUser) {
            Case ownedCase = new Case(
                Subject = 'Already Owned Case',
                Status  = 'New'
                // OwnerId defaults to running user = udayUser
            );
            insert ownedCase;
            backdateCase(ownedCase.Id);

            Test.startTest();
            CaseOwnerUpdate_Batch batch = new CaseOwnerUpdate_Batch();
            Database.executeBatch(batch, 200);
            Test.stopTest();

            // totalUpdated should be 0 — the case was already owned by uday.
            System.assertEquals(
                0,
                batch.totalUpdated,
                'Cases already owned by uday should not count as updated.'
            );
        }
    }

    // ── Test: target owner not found ──────────────────────────────────────────

    @IsTest
    static void testBatch_ownerNotFound_abortsCleanly() {

        // Do NOT create the target user — the batch should find no owner and abort.
        Case c = new Case(Subject = 'Orphan Case', Status = 'New');
        insert c;
        backdateCase(c.Id);

        Test.startTest();
        CaseOwnerUpdate_Batch batch = new CaseOwnerUpdate_Batch();
        Database.executeBatch(batch, 200);
        Test.stopTest();

        // Batch should have logged an error and processed 0 records.
        System.assertEquals(
            0,
            batch.totalProcessed,
            'No records should be processed when the target owner is missing.'
        );
        System.assert(
            !batch.errors.isEmpty(),
            'An error should be logged when the target owner is not found.'
        );
    }

    // ── Test: scheduler ───────────────────────────────────────────────────────

    @IsTest
    static void testScheduler() {

        createTargetUser(); // ensure owner exists

        Test.startTest();
        String jobId = System.schedule(
            'CaseOwnerUpdate Test Schedule',
            '0 0 2 * * ?',
            new CaseOwnerUpdate_Scheduler()
        );
        Test.stopTest();

        CronTrigger ct = [
            SELECT Id, CronExpression, State
            FROM   CronTrigger
            WHERE  Id = :jobId
        ];

        System.assertEquals('0 0 2 * * ?', ct.CronExpression, 'Cron expression mismatch.');
        System.assertEquals('WAITING',     ct.State,          'Scheduled job should be in WAITING state.');
    }
}
