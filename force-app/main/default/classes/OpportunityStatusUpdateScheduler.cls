/**
 * @class       OpportunityStatusUpdateScheduler
 * @description Schedulable class that fires OpportunityStatusUpdateBatch
 *              every day at 4 AM CET (03:00 UTC).
 *
 *              To activate, run this once in Anonymous Apex:
 *              ─────────────────────────────────────────────────────────────
 *              // Abort any existing job with the same name first
 *              for (CronTrigger ct : [
 *                  SELECT Id FROM CronTrigger
 *                  WHERE CronJobDetail.Name = 'OpportunityStatusUpdateScheduler'
 *              ]) {
 *                  System.abortJob(ct.Id);
 *              }
 *
 *              // Schedule: every day at 03:00 UTC  (= 04:00 CET)
 *              System.schedule(
 *                  'OpportunityStatusUpdateScheduler',
 *                  '0 0 3 * * ?',
 *                  new OpportunityStatusUpdateScheduler()
 *              );
 *              ─────────────────────────────────────────────────────────────
 *
 * @author      Uday Kumar Karekallu
 */
public class OpportunityStatusUpdateScheduler implements Schedulable {

    // Batch size of 200 is the Salesforce default; tune if hitting CPU limits
    private static final Integer BATCH_SIZE = 200;

    public void execute(SchedulableContext sc) {
        OpportunityStatusUpdateBatch batchJob = new OpportunityStatusUpdateBatch();
        Database.executeBatch(batchJob, BATCH_SIZE);
    }
}
