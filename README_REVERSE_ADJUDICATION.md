# ⚠️ REVERSE ADJUDICATION REPOSITORY

## 🚨 IMPORTANT - ONLY 8 FILES ARE RELEVANT 🚨

This repository contains **ONLY** the Reverse Adjudication components.

---

## ✅ FILES TO USE (8 files):

### 📂 Apex Classes (4 files):
1. `force-app/main/default/classes/TRM_ReverseAdjudicationService.cls`
2. `force-app/main/default/classes/TRM_ReverseAdjudicationService.cls-meta.xml`
3. `force-app/main/default/classes/TRM_ReverseAdjudicationServiceTest.cls`
4. `force-app/main/default/classes/TRM_ReverseAdjudicationServiceTest.cls-meta.xml`

### 🖥️ LWC Component (4 files):
5. `force-app/main/default/lwc/reverseAdjudicationQuickAction/reverseAdjudicationQuickAction.css`
6. `force-app/main/default/lwc/reverseAdjudicationQuickAction/reverseAdjudicationQuickAction.html`
7. `force-app/main/default/lwc/reverseAdjudicationQuickAction/reverseAdjudicationQuickAction.js`
8. `force-app/main/default/lwc/reverseAdjudicationQuickAction/reverseAdjudicationQuickAction.js-meta.xml`

---

## ❌ IGNORE ALL OTHER FILES

**ALL other files in this repository should be IGNORED.**

They were added by mistake during the initial commit.

---

## 🎯 What This Does

### Reverse Adjudication Service
- Reverses adjudication for authorized users (System Admins, Claims users, or Multi-Department Permission Set users)
- Resets Bill, Case, and Bill_Line_Item__c fields to pre-adjudication state
- Deletes all Payable__c records (undoes Payables Flow)
- Blocked if NetSuite status is 'Transferred' or 'Error'

### Quick Action Component
- Lightning Quick Action modal
- Shows on Case record page
- Verifies eligibility before allowing reversal
- Provides visual feedback and confirmation

---

## 📊 Test Coverage

- **Tests:** 13/13 passing (100%)
- **Code Coverage:** 83%
- **Deployed & Tested:** eobbcnb sandbox ✅

---

## 🚀 Deploy to Org

```bash
# Deploy Apex Classes
sf project deploy start \
  -m "ApexClass:TRM_ReverseAdjudicationService" \
  -m "ApexClass:TRM_ReverseAdjudicationServiceTest" \
  -o YOUR_ORG_ALIAS

# Deploy LWC Component
sf project deploy start \
  -m "LightningComponentBundle:reverseAdjudicationQuickAction" \
  -o YOUR_ORG_ALIAS

# Or deploy all at once
sf project deploy start \
  -m "ApexClass:TRM_ReverseAdjudicationService,ApexClass:TRM_ReverseAdjudicationServiceTest,LightningComponentBundle:reverseAdjudicationQuickAction" \
  -o YOUR_ORG_ALIAS \
  --test-level RunLocalTests
```

---

## 📝 Latest Changes (2026-04-08)

### NetSuite Integration Status Fix
- Added reset of `Bill.Bill_NetSuite_Integration_Status__c` to null
- Added reset of `Bill_Line_Item.BillLine_NetSuite_Integration_Status__c` to null
- Ensures consistency with new NetSuite integration functionality

---

## 🔐 Security

Only the following users can reverse adjudication:
- ✅ System Administrators
- ✅ Medivest Claims profile users
- ✅ Users with Medivest Multi-Department Permission Set

---

## ⚡ Functionality

### What Gets Reset on Reversion:

**Bill__c (12 fields):**
- Payee_Name__c
- BCN_Custom_Status__c
- Total_Paid__c
- TRM_Processed_Date__c
- TRM_EOB_Total_* (5 fields)
- TRM_payment_lifecycle__c
- Integration_Status__c
- Bill_NetSuite_Integration_Status__c

**Case (2 fields):**
- Current_Adjudication_Stage__c → 'Bill Review'
- Status → 'Bill Review'

**Bill_Line_Item__c (4 fields per line item):**
- Approved_Amount__c
- TRM_BCN_Custom_Status__c
- TRM_Payables_Ledger_Created__c
- BillLine_NetSuite_Integration_Status__c

**Payable__c:**
- ALL Payable records for the Bill are DELETED

---

## 🚫 Constraints

Reversal is **BLOCKED** if:
- Bill_NetSuite_Integration_Status__c = 'Transferred'
- Bill_NetSuite_Integration_Status__c = 'Error'
- Case.Status != 'Send To NS'
- Case.Current_Adjudication_Stage__c != 'Adjudicated'
- User is not authorized (not Admin/Claims/Multi-Dept)

---

## 📞 Support

For questions about this component:
- Contact: Trinity Relationship Management Team
- Date Created: 2026-02-05
- Last Updated: 2026-04-08

