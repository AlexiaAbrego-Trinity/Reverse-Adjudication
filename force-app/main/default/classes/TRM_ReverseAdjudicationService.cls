/**
 * @description Reverse Adjudication Service - Dedicated service for reverting adjudication
 * @author Trinity Relationship Management
 * @date 2026-02-05
 * 
 * RAY'S REQUIREMENTS (2026-02-05):
 * - Only allow reversal BEFORE NetSuite transfer
 * - Clear payee information
 * - Reset Bill to allow re-adjudication
 * - Window of ~10 minutes before batch runs
 * 
 * IMPORTANT: This is a NEW service - does NOT modify existing TRM_MedicalBillingService
 */
public with sharing class TRM_ReverseAdjudicationService {

    /**
     * @description Check if current user can reverse adjudication
     * @return Boolean true if user is System Administrator OR Medivest Claims user OR has Medivest Multi-Department Permission Set
     */
    private static Boolean canReverseAdjudication() {
        Id currentUserId = UserInfo.getUserId();

        // Get current user's profile name
        List<User> users = [
            SELECT Profile.Name
            FROM User
            WHERE Id = :currentUserId
            LIMIT 1
        ];

        if (users.isEmpty()) return false;

        String profileName = users[0].Profile.Name;

        // DEBUG: Log profile name to help troubleshoot
        System.debug('Current User Profile: ' + profileName);

        // Check if user is System Administrator
        String profileLower = profileName.toLowerCase();

        boolean isAdmin = profileLower.contains('system administrator') ||
                          profileLower.contains('sys admin') ||
                          profileLower == 'admin' ||
                          profileName == 'System Administrator';

        // Check if user has Medivest Claims profile
        boolean isClaimsProfile = profileLower.contains('medivest claims');

        // Check if user has Medivest Multi-Department Permission Set
        List<PermissionSetAssignment> permSets = [
            SELECT Id
            FROM PermissionSetAssignment
            WHERE AssigneeId = :currentUserId
            AND PermissionSet.Name = 'Medivest_Multi_Department'
            LIMIT 1
        ];

        boolean hasMultiDeptPermSet = !permSets.isEmpty();

        // DEBUG: Log permission check results
        System.debug('Is Admin: ' + isAdmin);
        System.debug('Is Claims Profile: ' + isClaimsProfile);
        System.debug('Has Multi-Dept Permission Set: ' + hasMultiDeptPermSet);

        // Return true if ANY condition is met (OR logic)
        return isAdmin || isClaimsProfile || hasMultiDeptPermSet;
    }

    /**
     * @description Check if adjudication can be reversed
     * @param caseId The Case record ID
     * @return ReverseEligibility wrapper with canReverse flag and details
     *
     * RAY'S CONSTRAINT: Only allow if Bill_NetSuite_Integration_Status__c != 'Transferred' and != 'Error'
     * SECURITY: System Administrators, Medivest Claims users, or users with Medivest Multi-Department Permission Set can reverse adjudication
     */
    @AuraEnabled(cacheable=true)
    public static ReverseEligibility checkReverseEligibility(Id caseId) {
        try {
            ReverseEligibility result = new ReverseEligibility();

            // SECURITY CHECK: Only authorized users can reverse adjudication
            if (!canReverseAdjudication()) {
                result.canReverse = false;
                result.reason = 'Only System Administrators, Medivest Claims users, or users with Medivest Multi-Department Permission Set can reverse adjudication';
                result.isAdmin = false;
                return result;
            }

            result.isAdmin = true;

            // Get Case with adjudication stage, status, and Bill NetSuite status
            List<Case> cases = [
                SELECT Id, CaseNumber, BCN__c, Status,
                       Current_Adjudication_Stage__c,
                       BCN__r.Bill_NetSuite_Integration_Status__c
                FROM Case
                WHERE Id = :caseId
                LIMIT 1
            ];

            if (cases.isEmpty()) {
                result.canReverse = false;
                result.reason = 'Case not found';
                return result;
            }

            Case currentCase = cases[0];

            if (currentCase.BCN__c == null) {
                result.canReverse = false;
                result.reason = 'No Bill record found for this Case';
                return result;
            }

            // Store status for UI display
            result.netsuiteStatus = currentCase.BCN__r?.Bill_NetSuite_Integration_Status__c;
            result.billStatus = currentCase.Current_Adjudication_Stage__c;

            // Check if case has been adjudicated
            if (currentCase.Current_Adjudication_Stage__c != 'Adjudicated') {
                result.canReverse = false;
                result.reason = 'Case has not been adjudicated yet (Current stage: ' + currentCase.Current_Adjudication_Stage__c + ')';
                return result;
            }

            // Check if Case is in "Send To NS" status
            if (currentCase.Status != 'Send To NS') {
                result.canReverse = false;
                result.reason = 'Case must be in "Send To NS" status to reverse (Current status: ' + currentCase.Status + ')';
                return result;
            }

            // RAY'S CONSTRAINT: Bill NetSuite status must be null or 'Pending' (not yet transferred or in error)
            if (String.isNotBlank(currentCase.BCN__r?.Bill_NetSuite_Integration_Status__c) &&
                currentCase.BCN__r.Bill_NetSuite_Integration_Status__c != 'Pending') {
                result.canReverse = false;

                // Specific message based on NetSuite status
                String netsuiteStatus = currentCase.BCN__r.Bill_NetSuite_Integration_Status__c;
                if (netsuiteStatus == 'Transferred') {
                    result.reason = 'Bill already transferred to NetSuite. Cannot reverse.';
                } else if (netsuiteStatus == 'Error') {
                    result.reason = 'Bill has NetSuite integration error. Cannot reverse.';
                } else {
                    result.reason = 'Bill NetSuite status (' + netsuiteStatus + ') prevents reversal.';
                }

                return result;
            }
            
            // All checks passed - can reverse
            result.canReverse = true;
            result.reason = 'Eligible for reversal';
            
            return result;
            
        } catch (Exception e) {
            throw new AuraHandledException('Error checking reverse eligibility: ' + e.getMessage());
        }
    }
    
    /**
     * @description Reverse adjudication - clear payee info, reset status
     * @param caseId The Case record ID
     * @return ReverseResult with success flag and details
     *
     * RAY'S REQUIREMENTS:
     * - Clear Payee_Name__c
     * - Reset BCN_Custom_Status__c to allow re-adjudication
     * - Reset Total_Paid__c
     * - Only works BEFORE NetSuite transfer
     *
     * SECURITY: System Administrators, Medivest Claims users, or users with Medivest Multi-Department Permission Set can execute reversal
     */
    @AuraEnabled
    public static ReverseResult reverseAdjudication(Id caseId) {
        try {
            // SECURITY CHECK: Only authorized users can reverse adjudication
            if (!canReverseAdjudication()) {
                throw new AuraHandledException('Access Denied: Only System Administrators, Medivest Claims users, or users with Medivest Multi-Department Permission Set can reverse adjudication');
            }

            // Double-check eligibility before proceeding
            ReverseEligibility eligibility = checkReverseEligibility(caseId);
            if (!eligibility.canReverse) {
                throw new AuraHandledException('Cannot reverse: ' + eligibility.reason);
            }

            // Get Case with Bill ID and Bill NetSuite status
            Case currentCase = [
                SELECT Id, CaseNumber, BCN__c,
                       Current_Adjudication_Stage__c,
                       BCN__r.Bill_NetSuite_Integration_Status__c
                FROM Case
                WHERE Id = :caseId
                LIMIT 1
            ];

            Savepoint sp = Database.setSavepoint();

            try {
                // 1. Get Bill record - Query all fields that need to be reset
                Bill__c bill = [
                    SELECT Id,
                           Payee_Name__c,
                           BCN_Custom_Status__c,
                           Total_Paid__c,
                           TRM_Processed_Date__c,
                           TRM_EOB_Total_Charges__c,
                           TRM_EOB_Total_Paid__c,
                           TRM_EOB_Total_Adjustments__c,
                           TRM_EOB_Total_3rd_Party_Resp__c,
                           TRM_EOB_Total_Patient_Resp__c,
                           TRM_payment_lifecycle__c,
                           Integration_Status__c,
                           Bill_NetSuite_Integration_Status__c
                    FROM Bill__c
                    WHERE Id = :currentCase.BCN__c
                    LIMIT 1
                ];

                // 2. Clear Bill fields (RAY'S REQUIREMENT + EOB fields)
                bill.Payee_Name__c = null;
                bill.BCN_Custom_Status__c = null;
                bill.Total_Paid__c = 0;

                // Reset EOB totals and processing fields
                bill.TRM_Processed_Date__c = null;
                bill.TRM_EOB_Total_Charges__c = null;
                bill.TRM_EOB_Total_Paid__c = null;
                bill.TRM_EOB_Total_Adjustments__c = null;
                bill.TRM_EOB_Total_3rd_Party_Resp__c = null;
                bill.TRM_EOB_Total_Patient_Resp__c = null;
                bill.TRM_payment_lifecycle__c = null;
                bill.Integration_Status__c = null;
                bill.Bill_NetSuite_Integration_Status__c = null;

                update bill;

                // 3. Reset Case to Bill Review stage (pre-adjudication)
                currentCase.Current_Adjudication_Stage__c = 'Bill Review';
                currentCase.Status = 'Bill Review';
                update currentCase;

                // Log reversal (no custom fields needed)
                System.debug('=== ADJUDICATION REVERSED ===');
                System.debug('User: ' + UserInfo.getName());
                System.debug('Case: ' + currentCase.Id);
                System.debug('Case Number: ' + currentCase.CaseNumber);
                System.debug('Bill: ' + bill.Id);
                System.debug('Timestamp: ' + System.now());

                // 3. Reset Bill Line Items (if needed)
                List<Bill_Line_Item__c> lineItems = [
                    SELECT Id,
                           Approved_Amount__c,
                           TRM_BCN_Custom_Status__c,
                           TRM_Payables_Ledger_Created__c,
                           BillLine_NetSuite_Integration_Status__c
                    FROM Bill_Line_Item__c
                    WHERE Bill__c = :currentCase.BCN__c
                ];

                Integer lineItemsReset = 0;
                if (!lineItems.isEmpty()) {
                    for (Bill_Line_Item__c item : lineItems) {
                        item.Approved_Amount__c = null;
                        item.TRM_BCN_Custom_Status__c = null; // Reset to null (not Pending)
                        item.TRM_Payables_Ledger_Created__c = false; // Reset flag to allow Payables Flow to run again
                        item.BillLine_NetSuite_Integration_Status__c = null; // Reset NetSuite integration status
                    }
                    update lineItems;
                    lineItemsReset = lineItems.size();
                }

                // 4. DELETE all Payable records related to this Bill (UNDO Payables Flow)
                List<Payable__c> payables = [
                    SELECT Id
                    FROM Payable__c
                    WHERE TRM_Bill__c = :currentCase.BCN__c
                ];

                Integer payablesDeleted = 0;
                if (!payables.isEmpty()) {
                    delete payables;
                    payablesDeleted = payables.size();
                }

                // 5. Return success result
                ReverseResult result = new ReverseResult();
                result.success = true;
                result.message = 'Adjudication reversed successfully. Bill unlocked for re-adjudication. ' +
                                 lineItemsReset + ' line item(s) reset. ' +
                                 payablesDeleted + ' Payable record(s) deleted.';
                result.lineItemsReset = lineItemsReset;
                result.payablesDeleted = payablesDeleted;

                return result;

            } catch (Exception e) {
                Database.rollback(sp);
                throw e;
            }

        } catch (Exception e) {
            throw new AuraHandledException('Error reversing adjudication: ' + e.getMessage());
        }
    }

    /**
     * Wrapper class for reverse eligibility check
     */
    public class ReverseEligibility {
        @AuraEnabled public Boolean canReverse;
        @AuraEnabled public String reason;
        @AuraEnabled public String netsuiteStatus;
        @AuraEnabled public String billStatus;
        @AuraEnabled public Boolean isAdmin;
    }

    /**
     * Wrapper class for reverse result
     */
    public class ReverseResult {
        @AuraEnabled public Boolean success;
        @AuraEnabled public String message;
        @AuraEnabled public Integer lineItemsReset;
        @AuraEnabled public Integer payablesDeleted;
    }
}

