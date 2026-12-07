public with sharing class AccountSummaryController {
    private static final LoggerUtility LOGGER = new LoggerUtility();
    @TestVisible
    private static final String FEEDBACK_COMPONENT_NAME = 'accountSummaryHorizontal';
    @TestVisible
    private static final String FEEDBACK_STATUS_ACTIVE = 'Pågående aktivitet';
    @TestVisible
    private static final String FEEDBACK_STATUS_CALM = 'Ingen pågående aktivitet';

    /**
     * @description Returns the full account summary (ongoing activity, history and written summary).
     * @param recordId Id of an Account or EmployerInquiry__c record.
     * @param months History period, 6 or 12. Other values default to 6.
     */
    @AuraEnabled(cacheable=true)
    public static AccountSummaryService.Summary getSummary(Id recordId, Integer months) {
        try {
            return AccountSummaryService.buildSummary(recordId, months);
        } catch (Exception e) {
            logError(String.valueOf(recordId), e);
            throw new AuraHandledException('Kunne ikke hente oversikt over arbeidsgiveren.');
        }
    }

    /**
     * @description Returns the records behind one row in "Pågående aktivitet".
     * @param recordId Id of an Account or EmployerInquiry__c record.
     * @param key Row key from AccountSummaryConfig.
     * Not cacheable, so the refresh button in the component always gets current data.
     */
    @AuraEnabled
    public static List<BadgeService.RecordWrapper> getRecords(Id recordId, String key) {
        try {
            return AccountSummaryService.getRecords(recordId, key);
        } catch (Exception e) {
            logError(key, e);
            throw new AuraHandledException('Kunne ikke hente poster.');
        }
    }

    /**
     * @description Registers in InAppFeedback__c that the component was opened on an EmployerInquiry__c.
     * Only the first open per inquiry is registered. Runs in system mode because users do not have access to InAppFeedback__c.
     * The status of ongoing activity at the time of opening is stored in Question__c.
     */
    @AuraEnabled
    public static void registerInquiryOpened(Id recordId, Boolean hasOngoingActivity) {
        if (recordId == null || recordId.getSObjectType() != EmployerInquiry__c.SObjectType) {
            return;
        }
        String inquiryId = String.valueOf(recordId);
        try {
            Integer existing = [
                SELECT COUNT()
                FROM InAppFeedback__c
                WHERE VoteKey__c = :inquiryId AND ComponentName__c = :FEEDBACK_COMPONENT_NAME
                WITH SYSTEM_MODE
            ];
            if (existing > 0) {
                return;
            }
            Database.insert(
                new InAppFeedback__c(
                    ComponentName__c = FEEDBACK_COMPONENT_NAME,
                    Page__c = String.valueOf(EmployerInquiry__c.SObjectType),
                    Question__c = hasOngoingActivity == true ? FEEDBACK_STATUS_ACTIVE : FEEDBACK_STATUS_CALM,
                    VoteKey__c = inquiryId
                ),
                AccessLevel.SYSTEM_MODE
            );
        } catch (Exception e) {
            logError(inquiryId, e);
        }
    }

    private static void logError(String referenceInfo, Exception e) {
        LOGGER.logMessage(
            LoggerUtility.LogLevel.Error,
            '',
            referenceInfo,
            e.getMessage(),
            e.getStackTraceString(),
            null,
            CRM_ApplicationDomain.Domain.POAB
        );
        LOGGER.publish();
    }
}
