import { LightningElement, track, wire } from 'lwc';
import { getPicklistValues, getObjectInfo } from 'lightning/uiObjectInfoApi';
import getOpportunities from '@salesforce/apex/OpportunityTableController.getOpportunities';
import OPPORTUNITY_OBJECT from '@salesforce/schema/Opportunity';
import STAGE_FIELD from '@salesforce/schema/Opportunity.StageName';

const COLUMNS = [
    { label: 'Opportunity Name', fieldName: 'Name', type: 'text', sortable: true },
    { label: 'Account Name', fieldName: 'AccountName', type: 'text', sortable: true },
    {
        label: 'Amount',
        fieldName: 'Amount',
        type: 'currency',
        sortable: true,
        typeAttributes: { currencyCode: 'USD', minimumFractionDigits: 2 }
    },
    { label: 'Stage', fieldName: 'StageName', type: 'text', sortable: true }
];

export default class OpportunityTable extends LightningElement {
    @track opportunities = [];
    @track filteredOpportunities = [];
    @track stageOptions = [{ label: '-- All Stages --', value: '' }];
    @track selectedStage = '';
    @track isLoading = true;
    @track error;

    columns = COLUMNS;

    // Get Opportunity object info (for record type ID)
    @wire(getObjectInfo, { objectApiName: OPPORTUNITY_OBJECT })
    objectInfo;

    // Get StageName picklist values dynamically
    @wire(getPicklistValues, {
        recordTypeId: '$objectInfo.data.defaultRecordTypeId',
        fieldApiName: STAGE_FIELD
    })
    wiredPicklistValues({ data, error }) {
        if (data) {
            const picklistOptions = data.values.map(item => ({
                label: item.label,
                value: item.value
            }));
            this.stageOptions = [{ label: '-- All Stages --', value: '' }, ...picklistOptions];
        } else if (error) {
            console.error('Error fetching picklist values', error);
        }
    }

    // Load opportunities from Apex
    @wire(getOpportunities)
    wiredOpportunities({ data, error }) {
        this.isLoading = false;
        if (data) {
            this.opportunities = data.map(opp => ({
                ...opp,
                AccountName: opp.Account ? opp.Account.Name : ''
            }));
            this.applyFilter();
            this.error = undefined;
        } else if (error) {
            this.error = 'Error loading opportunities: ' + (error.body?.message || error.message);
            this.opportunities = [];
            this.filteredOpportunities = [];
        }
    }

    handleStageChange(event) {
        this.selectedStage = event.detail.value;
        this.applyFilter();
    }

    applyFilter() {
        if (!this.selectedStage) {
            this.filteredOpportunities = [...this.opportunities];
        } else {
            this.filteredOpportunities = this.opportunities.filter(
                opp => opp.StageName === this.selectedStage
            );
        }
    }

    get hasRecords() {
        return this.filteredOpportunities && this.filteredOpportunities.length > 0;
    }
}
