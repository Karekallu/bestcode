/**
 * @description Batch Apex to reassign Cases with no status change in the last 10 days
 *              to the user with email uday19.fight@gmail.com.
 *
 *              Strategy:
 *              1. Query CaseHistory to collect Case IDs that had a Status change
 *                 within the last 10 days (these are "active" cases — skip them).
 *              2. The batch's start() query returns open Cases created at least
 *                 10 days ago whose IDs are NOT in that active set.
 *              3. execute() resolves the target owner once per batch chunk and
 *                 bulk-updates the OwnerId on all Cases in the scope.
 *
 * Run ad-hoc:
 *   Database.executeBatch(new CaseOwnerUpdate_Batch(), 200);
 *
 * Schedule via CaseOwnerUpdate_Scheduler.
 */
public with sharing class CaseOwnerUpdate_Batch implements Database.Batchable<SObject>, Database.Stateful {

    // ── Constants ────────────────────────────────────────────────────────────
    private static final String TARGET_OWNER_EMAIL = 'uday19.fight@gmail.com';
    private static final Integer STALE_DAYS        = 10;

    // ── Stateful counters ────────────────────────────────────────────────────
    @TestVisible private Integer totalProcessed = 0;
    @TestVisible private Integer totalUpdated   = 0;
    @TestVisible private List<String> errors    = new List<String>();

    // ── Cached owner Id (resolved once in start()) ───────────────────────────
    private Id targetOwnerId;

    // =========================================================================
    // start() — build the query locator
    // =========================================================================
    public Database.QueryLocator start(Database.BatchableContext bc) {

        // Resolve the target owner up front so every execute() chunk can reuse it.
        List<User> owners = [
            SELECT Id
            FROM   User
            WHERE  Email    = :TARGET_OWNER_EMAIL
            AND    IsActive = TRUE
            LIMIT  1
        ];

        if (owners.isEmpty()) {
            // Log and abort gracefully — no owner found means nothing safe to do.
            errors.add('Target owner not found for email: ' + TARGET_OWNER_EMAIL);
            // Return an empty locator so execute() is never called.
            return Database.getQueryLocator(
                'SELECT Id FROM Case WHERE Id = NULL'
            );
        }

        targetOwnerId = owners[0].Id;

        // Collect Case IDs that had a Status change within the last STALE_DAYS days.
        // These are considered "active" and must be excluded.
        Datetime cutoff = Datetime.now().addDays(-STALE_DAYS);

        List<CaseHistory> recentStatusChanges = [
            SELECT CaseId
            FROM   CaseHistory
            WHERE  Field       = 'Status'
            AND    CreatedDate >= :cutoff
        ];

        Set<Id> activeIds = new Set<Id>();
        for (CaseHistory ch : recentStatusChanges) {
            activeIds.add(ch.CaseId);
        }

        // If every case was recently updated, activeIds could be large.
        // We still pass it safely — SOQL IN clauses support up to 50 000 items.
        if (activeIds.isEmpty()) {
            // No recent status changes exist; all cases older than STALE_DAYS qualify.
            return Database.getQueryLocator(
                'SELECT Id, CaseNumber, Status, OwnerId ' +
                'FROM   Case ' +
                'WHERE  IsClosed    = FALSE ' +
                'AND    CreatedDate <= :cutoff'
            );
        }

        return Database.getQueryLocator([
            SELECT Id, CaseNumber, Status, OwnerId
            FROM   Case
            WHERE  IsClosed    = FALSE
            AND    CreatedDate <= :cutoff
            AND    Id          NOT IN :activeIds
        ]);
    }

    // =========================================================================
    // execute() — reassign each chunk
    // =========================================================================
    public void execute(Database.BatchableContext bc, List<Case> scope) {

        totalProcessed += scope.size();

        List<Case> toUpdate = new List<Case>();

        for (Case c : scope) {
            // Skip cases already owned by the target user.
            if (c.OwnerId != targetOwnerId) {
                toUpdate.add(new Case(
                    Id      = c.Id,
                    OwnerId = targetOwnerId
                ));
            }
        }

        if (toUpdate.isEmpty()) {
            return;
        }

        List<Database.SaveResult> results = Database.update(toUpdate, false);

        for (Integer i = 0; i < results.size(); i++) {
            if (results[i].isSuccess()) {
                totalUpdated++;
            } else {
                for (Database.Error err : results[i].getErrors()) {
                    errors.add(
                        'Case Id: ' + toUpdate[i].Id +
                        ' | Error: ' + err.getMessage()
                    );
                }
            }
        }
    }

    // =========================================================================
    // finish() — summary email / log
    // =========================================================================
    public void finish(Database.BatchableContext bc) {

        String summary =
            'CaseOwnerUpdate_Batch completed.\n' +
            'Total Processed : ' + totalProcessed + '\n' +
            'Total Updated   : ' + totalUpdated   + '\n' +
            'Errors          : ' + errors.size();

        if (!errors.isEmpty()) {
            summary += '\n\nError Details:\n' + String.join(errors, '\n');
        }

        System.debug(LoggingLevel.INFO, summary);

        // Optional: send an email to the org admin.
        List<String> adminEmails = new List<String>{ TARGET_OWNER_EMAIL };
        Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
        mail.setToAddresses(adminEmails);
        mail.setSubject('CaseOwnerUpdate_Batch — Execution Summary');
        mail.setPlainTextBody(summary);

        if (!Test.isRunningTest()) {
            Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ mail });
        }
    }
}
