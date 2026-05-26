public with sharing class OpportunityTableController {

    @AuraEnabled(cacheable=true)
    public static List<Opportunity> getOpportunities() {
        return [
            SELECT Id, Name, Account.Name, Amount, StageName
            FROM Opportunity
            WITH USER_MODE
            ORDER BY Name ASC
            LIMIT 1000
        ];
    }
}
