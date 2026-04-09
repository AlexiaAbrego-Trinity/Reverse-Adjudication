/**
 * @description Test class for TRM_ReverseAdjudicationService
 * @author Trinity Development Team
 * @date 2026-02-11
 */
@isTest
private class TRM_ReverseAdjudicationServiceTest {
    
    @testSetup
    static void setupTestData() {
        // Create test Account
        Account testAccount = new Account(Name = 'Test Patient Account');
        insert testAccount;
        
        // Create test Case
        Case testCase = new Case(
            Subject = 'Test Case for Reverse Adjudication',
            Status = 'Send To NS',
            Current_Adjudication_Stage__c = 'Adjudicated',
            Case_NetSuite_Integration_Status__c = 'Pending',
            AccountId = testAccount.Id
        );
        insert testCase;
        
        // Create test Bill
        Bill__c testBill = new Bill__c(
            Patient_Id__c = 'PAT-001',
            External_Id__c = 'EXT-001',
            Bill_Case_Data__c = testCase.Id,
            Total_Paid__c = 1000.00
        );
        insert testBill;
        
        // Link Bill to Case
        testCase.BCN__c = testBill.Id;
        update testCase;
        
        // Create test Bill Line Items
        List<Bill_Line_Item__c> lineItems = new List<Bill_Line_Item__c>();
        
        lineItems.add(new Bill_Line_Item__c(
            Bill__c = testBill.Id,
            CPT_HCPCS_NDC__c = '99213',
            Charge__c = 150.00,
            Approved_Amount__c = 150.00,
            TRM_BCN_Custom_Status__c = 'Processed',
            TRM_Payables_Ledger_Created__c = true,
            Service_Start_Date__c = Date.today().addDays(-30),
            Service_End_Date__c = Date.today().addDays(-30)
        ));

        lineItems.add(new Bill_Line_Item__c(
            Bill__c = testBill.Id,
            CPT_HCPCS_NDC__c = '99214',
            Charge__c = 200.00,
            Approved_Amount__c = 200.00,
            TRM_BCN_Custom_Status__c = 'Processed',
            TRM_Payables_Ledger_Created__c = true,
            Service_Start_Date__c = Date.today().addDays(-20),
            Service_End_Date__c = Date.today().addDays(-20)
        ));
        
        insert lineItems;
        
        // Create test Member Account
        Member_Account__c memberAccount = new Member_Account__c(
            Name = 'Test Member Account'
        );
        insert memberAccount;

        // Create test Payable records (simulating Payables Flow)
        List<Payable__c> payables = new List<Payable__c>();

        payables.add(new Payable__c(
            TRM_Bill__c = testBill.Id,
            TRM_Bill_Line_Item__c = lineItems[0].Id,
            TRM_Member_Account__c = memberAccount.Id,
            TRM_Payable_Amount__c = 150.00
        ));

        payables.add(new Payable__c(
            TRM_Bill__c = testBill.Id,
            TRM_Bill_Line_Item__c = lineItems[1].Id,
            TRM_Member_Account__c = memberAccount.Id,
            TRM_Payable_Amount__c = 200.00
        ));

        insert payables;
    }
    
    // ============ checkReverseEligibility Tests ============
    
    @isTest
    static void test_checkReverseEligibility_NonAdmin_Denied() {
        // Create non-admin user
        Profile standardProfile = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User nonAdminUser = new User(
            Alias = 'standt',
            Email = 'standarduser@testorg.com',
            EmailEncodingKey = 'UTF-8',
            LastName = 'Testing',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            ProfileId = standardProfile.Id,
            TimeZoneSidKey = 'America/Los_Angeles',
            UserName = 'standarduser' + DateTime.now().getTime() + '@testorg.com'
        );
        insert nonAdminUser;
        
        Case testCase = [SELECT Id FROM Case LIMIT 1];
        
        Test.startTest();
        TRM_ReverseAdjudicationService.ReverseEligibility result;
        System.runAs(nonAdminUser) {
            result = TRM_ReverseAdjudicationService.checkReverseEligibility(testCase.Id);
        }
        Test.stopTest();
        
        System.assertEquals(false, result.canReverse, 'Non-admin should not be able to reverse');
        System.assertEquals(false, result.isAdmin, 'Should indicate user is not admin');
        System.assert(result.reason.contains('System Administrator'), 'Should mention admin requirement');
    }
    
    @isTest
    static void test_checkReverseEligibility_ValidCase_CanReverse() {
        // Create admin user inline for this test
        Profile sysAdminProfile = [SELECT Id FROM Profile WHERE Name = 'System Administrator' LIMIT 1];
        User adminUser = new User(
            Alias = 'admin',
            Email = 'admin@testorg.com',
            EmailEncodingKey = 'UTF-8',
            LastName = 'AdminTest',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            ProfileId = sysAdminProfile.Id,
            TimeZoneSidKey = 'America/Los_Angeles',
            UserName = 'admin' + DateTime.now().getTime() + '@testorg.com'
        );
        insert adminUser;

        Case testCase = [SELECT Id FROM Case LIMIT 1];

        Test.startTest();
        TRM_ReverseAdjudicationService.ReverseEligibility result;
        System.runAs(adminUser) {
            result = TRM_ReverseAdjudicationService.checkReverseEligibility(testCase.Id);
        }
        Test.stopTest();

        // Running as System Admin
        System.assertEquals(true, result.canReverse, 'Should be eligible for reversal');
        System.assertEquals('Eligible for reversal', result.reason, 'Should show eligible reason');
    }

    @isTest
    static void test_checkReverseEligibility_CaseNotFound() {
        // Create admin user inline for this test
        Profile sysAdminProfile = [SELECT Id FROM Profile WHERE Name = 'System Administrator' LIMIT 1];
        User adminUser = new User(
            Alias = 'admin2',
            Email = 'admin2@testorg.com',
            EmailEncodingKey = 'UTF-8',
            LastName = 'AdminTest2',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            ProfileId = sysAdminProfile.Id,
            TimeZoneSidKey = 'America/Los_Angeles',
            UserName = 'admin2' + DateTime.now().getTime() + '@testorg.com'
        );
        insert adminUser;

        // Use a fake ID
        Id fakeCaseId = '500000000000000AAA';

        Test.startTest();
        TRM_ReverseAdjudicationService.ReverseEligibility result;
        System.runAs(adminUser) {
            result = TRM_ReverseAdjudicationService.checkReverseEligibility(fakeCaseId);
        }
        Test.stopTest();

        System.assertEquals(false, result.canReverse, 'Should not allow reversal for non-existent case');
        System.assertEquals('Case not found', result.reason, 'Should show case not found reason');
    }

    @isTest
    static void test_checkReverseEligibility_NoBill() {
        // Create admin user inline for this test
        Profile sysAdminProfile = [SELECT Id FROM Profile WHERE Name = 'System Administrator' LIMIT 1];
        User adminUser = new User(
            Alias = 'admin3',
            Email = 'admin3@testorg.com',
            EmailEncodingKey = 'UTF-8',
            LastName = 'AdminTest3',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            ProfileId = sysAdminProfile.Id,
            TimeZoneSidKey = 'America/Los_Angeles',
            UserName = 'admin3' + DateTime.now().getTime() + '@testorg.com'
        );
        insert adminUser;

        // Create case without Bill
        Case caseWithoutBill = new Case(
            Subject = 'Test Case Without Bill',
            Status = 'New'
        );
        insert caseWithoutBill;

        Test.startTest();
        TRM_ReverseAdjudicationService.ReverseEligibility result;
        System.runAs(adminUser) {
            result = TRM_ReverseAdjudicationService.checkReverseEligibility(caseWithoutBill.Id);
        }
        Test.stopTest();

        System.assertEquals(false, result.canReverse, 'Should not allow reversal without Bill');
        System.assertEquals('No Bill record found for this Case', result.reason, 'Should show no bill reason');
    }

    @isTest
    static void test_checkReverseEligibility_NotAdjudicated() {
        Case testCase = [SELECT Id FROM Case LIMIT 1];
        testCase.Current_Adjudication_Stage__c = 'Keying';
        update testCase;

        Test.startTest();
        TRM_ReverseAdjudicationService.ReverseEligibility result =
            TRM_ReverseAdjudicationService.checkReverseEligibility(testCase.Id);
        Test.stopTest();

        System.assertEquals(false, result.canReverse, 'Should not allow reversal if not adjudicated');
    }

    @isTest
    static void test_checkReverseEligibility_WrongStatus() {
        Case testCase = [SELECT Id FROM Case LIMIT 1];
        testCase.Status = 'Closed';
        update testCase;

        Test.startTest();
        TRM_ReverseAdjudicationService.ReverseEligibility result =
            TRM_ReverseAdjudicationService.checkReverseEligibility(testCase.Id);
        Test.stopTest();

        System.assertEquals(false, result.canReverse, 'Should not allow reversal if wrong status');
    }

    @isTest
    static void test_checkReverseEligibility_AlreadyTransferred() {
        Case testCase = [SELECT Id FROM Case LIMIT 1];
        testCase.Case_NetSuite_Integration_Status__c = 'Transferred';
        update testCase;

        Test.startTest();
        TRM_ReverseAdjudicationService.ReverseEligibility result =
            TRM_ReverseAdjudicationService.checkReverseEligibility(testCase.Id);
        Test.stopTest();

        System.assertEquals(false, result.canReverse, 'Should not allow reversal if already transferred');
    }

    // ============ reverseAdjudication Tests ============

    @isTest
    static void test_reverseAdjudication_Success() {
        // Create admin user inline for this test
        Profile sysAdminProfile = [SELECT Id FROM Profile WHERE Name = 'System Administrator' LIMIT 1];
        User adminUser = new User(
            Alias = 'admin2',
            Email = 'admin2@testorg.com',
            EmailEncodingKey = 'UTF-8',
            LastName = 'AdminTest2',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            ProfileId = sysAdminProfile.Id,
            TimeZoneSidKey = 'America/Los_Angeles',
            UserName = 'admin2' + DateTime.now().getTime() + '@testorg.com'
        );
        insert adminUser;

        Case testCase = [SELECT Id, BCN__c FROM Case LIMIT 1];

        // Verify initial state
        List<Payable__c> payablesBefore = [SELECT Id FROM Payable__c WHERE TRM_Bill__c = :testCase.BCN__c];
        System.assertEquals(2, payablesBefore.size(), 'Should have 2 Payables before reversal');

        Test.startTest();
        TRM_ReverseAdjudicationService.ReverseResult result;
        System.runAs(adminUser) {
            result = TRM_ReverseAdjudicationService.reverseAdjudication(testCase.Id);
        }
        Test.stopTest();

        // Verify result
        System.assertEquals(true, result.success, 'Reversal should succeed');
        System.assertEquals(2, result.lineItemsReset, 'Should reset 2 line items');
        System.assertEquals(2, result.payablesDeleted, 'Should delete 2 Payables');

        // Verify Bill was reset
        Bill__c billAfter = [SELECT Id, Total_Paid__c FROM Bill__c WHERE Id = :testCase.BCN__c];
        System.assertEquals(0, billAfter.Total_Paid__c, 'Total paid should be reset to 0');

        // Verify Case was reset
        Case caseAfter = [SELECT Id, Current_Adjudication_Stage__c, Status FROM Case WHERE Id = :testCase.Id];
        System.assertEquals('Bill Review', caseAfter.Current_Adjudication_Stage__c, 'Stage should be reset to Bill Review');
        System.assertEquals('Bill Review', caseAfter.Status, 'Status should be reset to Bill Review');

        // Verify Line Items were reset
        List<Bill_Line_Item__c> lineItemsAfter = [
            SELECT Id, Approved_Amount__c, TRM_BCN_Custom_Status__c, TRM_Payables_Ledger_Created__c
            FROM Bill_Line_Item__c
            WHERE Bill__c = :testCase.BCN__c
        ];
        for (Bill_Line_Item__c item : lineItemsAfter) {
            System.assertEquals(null, item.Approved_Amount__c, 'Approved amount should be cleared');
            System.assertEquals(null, item.TRM_BCN_Custom_Status__c, 'Status should be reset');
            System.assertEquals(false, item.TRM_Payables_Ledger_Created__c, 'Payables flag should be reset');
        }

        // Verify Payables were deleted
        List<Payable__c> payablesAfter = [SELECT Id FROM Payable__c WHERE TRM_Bill__c = :testCase.BCN__c];
        System.assertEquals(0, payablesAfter.size(), 'All Payables should be deleted');
    }

    @isTest
    static void test_reverseAdjudication_NonAdmin_Denied() {
        // Create non-admin user
        Profile standardProfile = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User nonAdminUser = new User(
            Alias = 'standt2',
            Email = 'standarduser2@testorg.com',
            EmailEncodingKey = 'UTF-8',
            LastName = 'Testing2',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            ProfileId = standardProfile.Id,
            TimeZoneSidKey = 'America/Los_Angeles',
            UserName = 'standarduser2' + DateTime.now().getTime() + '@testorg.com'
        );
        insert nonAdminUser;

        Case testCase = [SELECT Id FROM Case LIMIT 1];

        Test.startTest();
        Boolean exceptionThrown = false;
        System.runAs(nonAdminUser) {
            try {
                TRM_ReverseAdjudicationService.reverseAdjudication(testCase.Id);
            } catch (AuraHandledException e) {
                exceptionThrown = true;
            }
        }
        Test.stopTest();

        System.assert(exceptionThrown, 'Should throw exception for non-admin');
    }

    @isTest
    static void test_reverseAdjudication_NotEligible() {
        Case testCase = [SELECT Id FROM Case LIMIT 1];
        testCase.Case_NetSuite_Integration_Status__c = 'Transferred';
        update testCase;

        Test.startTest();
        Boolean exceptionThrown = false;
        try {
            TRM_ReverseAdjudicationService.reverseAdjudication(testCase.Id);
        } catch (AuraHandledException e) {
            exceptionThrown = true;
        }
        Test.stopTest();

        System.assert(exceptionThrown, 'Should throw exception when not eligible');
    }

    // ============ Wrapper Class Tests ============

    @isTest
    static void test_ReverseEligibility_Wrapper() {
        TRM_ReverseAdjudicationService.ReverseEligibility wrapper = new TRM_ReverseAdjudicationService.ReverseEligibility();
        wrapper.canReverse = true;
        wrapper.reason = 'Test';
        wrapper.netsuiteStatus = 'Pending';
        wrapper.billStatus = 'Adjudicated';
        wrapper.isAdmin = true;

        System.assertEquals(true, wrapper.canReverse, 'Wrapper should store canReverse');
        System.assertEquals('Test', wrapper.reason, 'Wrapper should store reason');
    }

    @isTest
    static void test_ReverseResult_Wrapper() {
        TRM_ReverseAdjudicationService.ReverseResult wrapper = new TRM_ReverseAdjudicationService.ReverseResult();
        wrapper.success = true;
        wrapper.message = 'Test message';
        wrapper.lineItemsReset = 5;
        wrapper.payablesDeleted = 3;

        System.assertEquals(true, wrapper.success, 'Wrapper should store success');
        System.assertEquals('Test message', wrapper.message, 'Wrapper should store message');
        System.assertEquals(5, wrapper.lineItemsReset, 'Wrapper should store lineItemsReset');
        System.assertEquals(3, wrapper.payablesDeleted, 'Wrapper should store payablesDeleted');
    }
}

