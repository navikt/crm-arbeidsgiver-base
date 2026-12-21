@IsTest
private class TAG_CollaborationParticipantsTest {
    private static final String COLLABORATION_USER_LAST_NAME = 'Collaboration test user';

    @TestSetup
    static void createRecords() {
        TAG_TestDataFactory.createUserWithPermset(
            COLLABORATION_USER_LAST_NAME,
            new List<String>{ 'Arbeidsgiver_base', 'Arbeidsgiver_Samarbeid' }
        );
        System.runAs(getCollaborationUser()) {
            Account employer = new Account(Name = 'Employer');
            Account otherEmployer = new Account(Name = 'Other employer');
            insert as system new List<Account>{ employer, otherEmployer };
            insert as system new List<Contact>{
                new Contact(LastName = 'Participant', AccountId = employer.Id),
                new Contact(LastName = 'External contact', AccountId = otherEmployer.Id)
            };
            insert as system new List<Collaboration__c>{
                new Collaboration__c(Name = 'Collaboration', TAG_Account__c = employer.Id),
                new Collaboration__c(Name = 'Another collaboration', TAG_Account__c = employer.Id),
                new Collaboration__c(Name = 'Other employer collaboration', TAG_Account__c = otherEmployer.Id),
                new Collaboration__c(Name = 'Without employer')
            };
        }
    }

    private static User getCollaborationUser() {
        return [SELECT Id FROM User WHERE LastName = :COLLABORATION_USER_LAST_NAME WITH SYSTEM_MODE];
    }

    @IsTest
    static void addsContactAndRemovesOnlyItsParticipantRecord() {
        System.runAs(getCollaborationUser()) {
            Id collaborationId = [SELECT Id FROM Collaboration__c WHERE Name = 'Collaboration'].Id;
            Id otherCollaborationId = [SELECT Id FROM Collaboration__c WHERE Name = 'Another collaboration'].Id;
            Id contactId = [SELECT Id FROM Contact WHERE LastName = 'Participant'].Id;
            TAG_CollaborationParticipantsController.addParticipant(collaborationId, contactId);
            List<Collaboration_Participant__c> participants = TAG_CollaborationParticipantsController.getParticipants(
                collaborationId
            );
            Assert.areEqual(1, participants.size());
            Assert.areEqual('Participant', participants[0].Contact__r.Name);
            Assert.areEqual('Participant', participants[0].Name);

            try {
                TAG_CollaborationParticipantsController.removeParticipant(otherCollaborationId, participants[0].Id);
                Assert.fail('Should not remove a participant from another collaboration');
            } catch (AuraHandledException expected) {
                Assert.areEqual(1, TAG_CollaborationParticipantsController.getParticipants(collaborationId).size());
            }

            TAG_CollaborationParticipantsController.removeParticipant(collaborationId, participants[0].Id);
            Assert.isTrue(TAG_CollaborationParticipantsController.getParticipants(collaborationId).isEmpty());
            Assert.areEqual(1, [SELECT COUNT() FROM Contact WHERE Id = :contactId]);
        }
    }

    @IsTest
    static void addsAndRemovesAccountTeamUserWithoutChangingTeamMembership() {
        User teammate = TAG_TestDataFactory.createStandardUser('Collaboration teammate');
        System.runAs(getCollaborationUser()) {
            Collaboration__c collaboration = [
                SELECT Id, TAG_Account__c
                FROM Collaboration__c
                WHERE Name = 'Collaboration'
            ];
            Collaboration__c other = [
                SELECT Id, TAG_Account__c
                FROM Collaboration__c
                WHERE Name = 'Other employer collaboration'
            ];
            AccountTeamMember teamMember = new AccountTeamMember(
                AccountId = collaboration.TAG_Account__c,
                UserId = teammate.Id
            );
            insert as system teamMember;

            Assert.areEqual(
                new List<Id>{ teammate.Id },
                TAG_CollaborationParticipantsController.getTeamMemberUserIds(collaboration.TAG_Account__c)
            );
            Assert.isTrue(TAG_CollaborationParticipantsController.getTeamMemberUserIds(other.TAG_Account__c).isEmpty());
            assertNavParticipantRejected(other.Id, teammate.Id, 0);
            TAG_CollaborationParticipantsController.addNavParticipant(collaboration.Id, teammate.Id);
            assertNavParticipantRejected(collaboration.Id, teammate.Id, 1);

            List<Collaboration_Participant__c> participants = TAG_CollaborationParticipantsController.getParticipants(
                collaboration.Id
            );
            Assert.areEqual(1, participants.size());
            Id participantId = participants[0].Id;
            Collaboration_Participant__c saved = [
                SELECT User__c, Contact__c, IsNavEmployee__c, Name, User__r.Name
                FROM Collaboration_Participant__c
                WHERE Id = :participantId
            ];
            Assert.areEqual(teammate.Id, saved.User__c);
            Assert.isNull(saved.Contact__c);
            Assert.isTrue(saved.IsNavEmployee__c);
            Assert.areEqual(saved.User__r.Name, saved.Name);

            TAG_CollaborationParticipantsController.removeParticipant(collaboration.Id, saved.Id);
            Assert.isTrue(TAG_CollaborationParticipantsController.getParticipants(collaboration.Id).isEmpty());
            Assert.areEqual(1, [SELECT COUNT() FROM AccountTeamMember WHERE Id = :teamMember.Id]);
        }
    }

    private static void assertNavParticipantRejected(Id collaborationId, Id userId, Integer expectedCount) {
        try {
            TAG_CollaborationParticipantsController.addNavParticipant(collaborationId, userId);
            Assert.fail('Should reject the Nav participant');
        } catch (AuraHandledException expected) {
            Assert.areEqual(
                expectedCount,
                TAG_CollaborationParticipantsController.getParticipants(collaborationId).size()
            );
        }
    }

    @IsTest
    static void rejectsCrossAccountContactsMissingAccountsAndDuplicates() {
        System.runAs(getCollaborationUser()) {
            Id collaborationId = [SELECT Id FROM Collaboration__c WHERE Name = 'Collaboration'].Id;
            Id withoutEmployerId = [SELECT Id FROM Collaboration__c WHERE Name = 'Without employer'].Id;
            Id contactId = [SELECT Id FROM Contact WHERE LastName = 'Participant'].Id;
            Id externalContactId = [SELECT Id FROM Contact WHERE LastName = 'External contact'].Id;

            assertParticipantRejected(collaborationId, externalContactId, 0);
            assertParticipantRejected(withoutEmployerId, contactId, 0);
            TAG_CollaborationParticipantsController.addParticipant(collaborationId, contactId);
            assertParticipantRejected(collaborationId, contactId, 1);
        }
    }

    private static void assertParticipantRejected(Id collaborationId, Id contactId, Integer expectedCount) {
        try {
            TAG_CollaborationParticipantsController.addParticipant(collaborationId, contactId);
            Assert.fail('Should reject the participant');
        } catch (AuraHandledException expected) {
            Assert.areEqual(
                expectedCount,
                TAG_CollaborationParticipantsController.getParticipants(collaborationId).size()
            );
        }
    }
}
