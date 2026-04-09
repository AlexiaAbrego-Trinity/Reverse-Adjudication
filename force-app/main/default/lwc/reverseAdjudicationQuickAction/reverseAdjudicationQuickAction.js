/**
 * Reverse Adjudication Quick Action
 * 
 * Allows administrators to reverse adjudication BEFORE NetSuite transfer
 * 
 * RAY'S REQUIREMENTS:
 * - Only allow reversal if Bill_NetSuite_Integration_Status__c != 'Transferred'
 * - Clear payee information
 * - Reset adjudication amounts
 * - Unlock record for editing
 * - Require re-adjudication
 * 
 * @author Trinity
 * @date 2026-02-05
 */
import { LightningElement, api, track, wire } from 'lwc';
import { CloseActionScreenEvent } from 'lightning/actions';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { getRecord } from 'lightning/uiRecordApi';
import checkReverseEligibility from '@salesforce/apex/TRM_ReverseAdjudicationService.checkReverseEligibility';
import reverseAdjudication from '@salesforce/apex/TRM_ReverseAdjudicationService.reverseAdjudication';

// Case fields - BCN__c is the lookup to Bill__c
const CASE_FIELDS = [
    'Case.Id',
    'Case.CaseNumber',
    'Case.BCN__c'
];

export default class ReverseAdjudicationQuickAction extends LightningElement {
    @api recordId; // Case ID from Quick Action
    @track showModal = false;
    @track isLoading = true;
    @track isProcessing = false;
    
    // Eligibility data
    @track canReverse = false;
    @track eligibilityReason = '';
    @track netsuiteStatus = '';
    @track isAdmin = false;

    caseNumber = null;

    // Wire Case data
    @wire(getRecord, { recordId: '$recordId', fields: CASE_FIELDS })
    wiredCase({ error, data }) {
        if (data) {
            this.caseNumber = data.fields.CaseNumber?.value;
            this.checkEligibility();
        } else if (error) {
            console.error('Error loading Case data:', error);
            this.isLoading = false;
            this.showToast('Error', 'Failed to load Case data', 'error');
        }
    }

    connectedCallback() {
        // Auto-open modal when Quick Action loads
        this.showModal = true;
    }

    disconnectedCallback() {
        // Cleanup if needed
    }

    /**
     * Check if adjudication can be reversed
     */
    async checkEligibility() {
        this.isLoading = true;

        try {
            const result = await checkReverseEligibility({ caseId: this.recordId });

            this.canReverse = result.canReverse;
            this.eligibilityReason = result.reason;
            this.netsuiteStatus = result.netsuiteStatus;
            this.isAdmin = result.isAdmin;

            console.log('Reverse eligibility:', result);

        } catch (error) {
            console.error('Error checking eligibility:', error);
            this.canReverse = false;
            this.eligibilityReason = error.body?.message || 'Error checking eligibility';
            this.showToast('Error', this.eligibilityReason, 'error');
        } finally {
            this.isLoading = false;
        }
    }

    /**
     * Check if bill is transferred to NetSuite
     */
    get isTransferred() {
        return this.netsuiteStatus === 'Transferred';
    }

    /**
     * Get formatted NetSuite status display text
     */
    get netsuiteStatusDisplay() {
        if (!this.netsuiteStatus || this.netsuiteStatus === '') {
            return 'Not Set';
        }
        return this.netsuiteStatus;
    }

    /**
     * Get reverse button label
     */
    get reverseButtonLabel() {
        return this.isProcessing ? 'Reversing...' : 'Reverse Adjudication';
    }



    /**
     * Execute reverse adjudication
     */
    async handleReverse() {
        if (this.isProcessing) return;

        this.isProcessing = true;

        try {
            const result = await reverseAdjudication({
                caseId: this.recordId
            });

            if (result.success) {
                this.showToast('Success', result.message, 'success');

                // Close modal and refresh page
                setTimeout(() => {
                    this.closeModal();
                    // Refresh the page to show updated data
                    window.location.reload();
                }, 1500);
            } else {
                this.showToast('Error', result.message || 'Failed to reverse adjudication', 'error');
                this.isProcessing = false;
            }

        } catch (error) {
            console.error('Error reversing adjudication:', error);
            this.showToast('Error', error.body?.message || 'Failed to reverse adjudication', 'error');
            this.isProcessing = false;
        }
    }

    /**
     * Close modal and Quick Action
     */
    closeModal() {
        this.showModal = false;
        this.dispatchEvent(new CloseActionScreenEvent());
    }

    /**
     * Handle cancel button
     */
    handleCancel() {
        this.closeModal();
    }

    /**
     * Show toast notification
     */
    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({
            title: title,
            message: message,
            variant: variant
        }));
    }

    /**
     * Handle escape key to close modal
     */
    handleKeyDown = (event) => {
        if (event.key === 'Escape' && this.showModal) {
            this.closeModal();
        }
    }
}

