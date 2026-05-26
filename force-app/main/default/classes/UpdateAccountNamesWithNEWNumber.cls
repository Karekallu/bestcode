public with sharing class UpdateAccountNamesWithNEWNumber {

    @InvocableMethod(label='Update Account Names With NEW Number' description='Appends NEW + a sequential number to Account Names')
    public static void updateAccountNames(List<List<Id>> accountIdLists) {
        Set<Id> accountIds = new Set<Id>();
        for (List<Id> ids : accountIdLists) {
            accountIds.addAll(ids);
        }

        List<Account> accounts = [
            SELECT Id, Name
            FROM Account
            WHERE Id IN :accountIds
            WITH USER_MODE
        ];

        List<Account> toUpdate = new List<Account>();
        Integer counter = 1;
        for (Account acc : accounts) {
            acc.Name = acc.Name + ' NEW' + counter;
            toUpdate.add(acc);
            counter++;
        }

        if (!toUpdate.isEmpty()) {
            update as user toUpdate;
        }
    }
}
