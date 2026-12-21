public with sharing class TAG_CollaborationParticipantsController {
    @AuraEnabled(cacheable=true)
    public static List<Collaboration_Participant__c> getParticipants(Id collaborationId) {
        return [
            SELECT Id, Name, Contact__r.Name, User__c, User__r.Name
            FROM Collaboration_Participant__c
            WHERE Collaboration__c = :collaborationId AND (Contact__c != NULL OR User__c != NULL)
            WITH USER_MODE
            ORDER BY Contact__r.Name NULLS LAST, User__r.Name, Id
        ];
    }

    @AuraEnabled(cacheable=true)
    public static List<Id> getTeamMemberUserIds(Id accountId) {
        List<Id> userIds = new List<Id>();
        for (AccountTeamMember member : [
            SELECT UserId
            FROM AccountTeamMember
            WHERE AccountId = :accountId
            WITH USER_MODE
        ]) {
            userIds.add(member.UserId);
        }
        return userIds;
    }

    @AuraEnabled
    public static void addParticipant(Id collaborationId, Id contactId) {
        Id accountId = getAccountForUpdate(collaborationId);
        List<Contact> contacts = [
            SELECT Name
            FROM Contact
            WHERE Id = :contactId AND AccountId = :accountId
            WITH USER_MODE
        ];
        if (contacts.isEmpty()) {
            throw new AuraHandledException('Velg en kontakt som tilhører samme arbeidsgiver som samarbeidet.');
        }
        List<Collaboration_Participant__c> existingParticipants = [
            SELECT Id
            FROM Collaboration_Participant__c
            WHERE Collaboration__c = :collaborationId AND Contact__c = :contactId
            WITH USER_MODE
            LIMIT 1
        ];
        if (!existingParticipants.isEmpty()) {
            throw new AuraHandledException('Kontakten er allerede lagt til som deltaker.');
        }

        insert as user new Collaboration_Participant__c(
            Collaboration__c = collaborationId,
            Contact__c = contactId,
            Name = contacts[0].Name.left(Collaboration_Participant__c.Name.getDescribe().getLength())
        );
    }

    @AuraEnabled
    public static void addNavParticipant(Id collaborationId, Id userId) {
        Id accountId = getAccountForUpdate(collaborationId);
        List<AccountTeamMember> members = [
            SELECT User.Name
            FROM AccountTeamMember
            WHERE AccountId = :accountId AND UserId = :userId
            WITH USER_MODE
            LIMIT 1
        ];
        if (members.isEmpty()) {
            throw new AuraHandledException('Velg en deltaker fra arbeidsgiverens kontoteam.');
        }
        List<Collaboration_Participant__c> existingParticipants = [
            SELECT Id
            FROM Collaboration_Participant__c
            WHERE Collaboration__c = :collaborationId AND User__c = :userId
            WITH USER_MODE
            LIMIT 1
        ];
        if (!existingParticipants.isEmpty()) {
            throw new AuraHandledException('Brukeren er allerede lagt til som deltaker.');
        }

        insert as user new Collaboration_Participant__c(
            Collaboration__c = collaborationId,
            User__c = userId,
            IsNavEmployee__c = true,
            Name = members[0].User.Name.left(Collaboration_Participant__c.Name.getDescribe().getLength())
        );
    }

    @AuraEnabled
    public static void removeParticipant(Id collaborationId, Id participantId) {
        List<Collaboration_Participant__c> participants = [
            SELECT Id
            FROM Collaboration_Participant__c
            WHERE
                Id = :participantId
                AND Collaboration__c = :collaborationId
                AND (Contact__c != NULL
                OR User__c != NULL)
            WITH USER_MODE
        ];
        if (participants.isEmpty()) {
            throw new AuraHandledException('Fant ikke deltakeren i dette samarbeidet.');
        }
        delete as user participants;
    }

    private static Id getAccountForUpdate(Id collaborationId) {
        List<Collaboration__c> collaborations = [
            SELECT TAG_Account__c
            FROM Collaboration__c
            WHERE Id = :collaborationId
            WITH USER_MODE
            FOR UPDATE
        ];
        if (collaborations.isEmpty() || collaborations[0].TAG_Account__c == null) {
            throw new AuraHandledException('Samarbeidet må være knyttet til en arbeidsgiver.');
        }
        return collaborations[0].TAG_Account__c;
    }
}
