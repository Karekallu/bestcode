/**
 * @class       OpportunityStatusUpdateBatch
 * @description Batch class that reassigns ownership of stale Opportunities
 *              (no updates in the last 30 days) to Uday Kumar Karekallu.
 *              Scheduled to run daily at 2 AM CET via OpportunityStatusUpdateScheduler.
 * @author      Uday Kumar Karekallu
 */
public class OpportunityStatusUpdateBatch implements Database.Batchable<SObject>, Database.Stateful {

    private static final Integer STALE_DAYS     = 30;
    private static final String  NEW_OWNER_NAME = 'Uday Kumar Karekallu';

    private Id      newOwnerId;
    private Integer recordsProcessed = 0;
    private Integer recordsFailed    = 0;

    // ─── Start ───────────────────────────────────────────────────────────────

    public Database.QueryLocator start(Database.BatchableContext bc) {
        newOwnerId = resolveOwnerId();

        DateTime staleThreshold = DateTime.now().addDays(-STALE_DAYS);

        return Database.getQueryLocator([
            SELECT Id, Name, OwnerId, LastModifiedDate
            FROM   Opportunity
            WHERE  LastModifiedDate <= :staleThreshold
            AND    IsClosed          = false
        ]);
    }

    // ─── Execute ──────────────────────────────────────────────────────────────

    public void execute(Database.BatchableContext bc, List<Opportunity> oppScope) {
        List<Opportunity> oppsToUpdate = new List<Opportunity>();

        for (Opportunity opp : oppScope) {
            if (opp.OwnerId != newOwnerId) {
                oppsToUpdate.add(new Opportunity(
                    Id      = opp.Id,
                    OwnerId = newOwnerId
                ));
            }
        }

        if (oppsToUpdate.isEmpty()) {
            return;
        }

        List<Database.SaveResult> results = Database.update(oppsToUpdate, false);

        for (Database.SaveResult result : results) {
            if (result.isSuccess()) {
                recordsProcessed++;
            } else {
                recordsFailed++;
                for (Database.Error err : result.getErrors()) {
                    System.debug(LoggingLevel.ERROR,
                        'OpportunityStatusUpdateBatch - Update failed | Id: ' +
                        result.getId() + ' | Error: ' + err.getMessage()
                    );
                }
            }
        }
    }

    // ─── Finish ───────────────────────────────────────────────────────────────

    public void finish(Database.BatchableContext bc) {
        System.debug(LoggingLevel.INFO,
            'OpportunityStatusUpdateBatch completed | ' +
            'Processed: ' + recordsProcessed + ' | ' +
            'Failed: '    + recordsFailed
        );
    }

    // ─── Helper ───────────────────────────────────────────────────────────────

    private Id resolveOwnerId() {
        List<User> users = [
            SELECT Id
            FROM   User
            WHERE  Name     = :NEW_OWNER_NAME
            AND    IsActive = true
            LIMIT  1
        ];

        if (users.isEmpty()) {
            throw new BatchException(
                'OpportunityStatusUpdateBatch: No active user found with name "' +
                NEW_OWNER_NAME + '". Batch aborted.'
            );
        }

        return users[0].Id;
    }

    // ─── Custom Exception ─────────────────────────────────────────────────────

    public class BatchException extends Exception {}
}
