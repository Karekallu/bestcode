/**
 * @description Scheduler for CaseOwnerUpdate_Batch.
 *
 * Schedule from Anonymous Apex (runs daily at 2 AM):
 *   System.schedule(
 *       'CaseOwnerUpdate Daily 2AM',
 *       '0 0 2 * * ?',
 *       new CaseOwnerUpdate_Scheduler()
 *   );
 *
 * Cron expression format: Seconds Minutes Hours Day-of-Month Month Day-of-Week
 */
public with sharing class CaseOwnerUpdate_Scheduler implements Schedulable {

    private static final Integer BATCH_SIZE = 200;

    public void execute(SchedulableContext sc) {
        Database.executeBatch(new CaseOwnerUpdate_Batch(), BATCH_SIZE);
    }
}
