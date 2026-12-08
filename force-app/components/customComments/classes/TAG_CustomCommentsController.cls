public with sharing class TAG_CustomCommentsController {
    public class CommentsPage {
        @AuraEnabled
        public List<TAG_CollaborationComment__c> comments;
        @AuraEnabled
        public Boolean hasMore;
    }

    @AuraEnabled
    public static CommentsPage getComments(Id collaborationId, Id beforeCommentId) {
        requireCollaboration(collaborationId);
        Datetime beforeDate;
        if (beforeCommentId != null) {
            List<TAG_CollaborationComment__c> cursors = [
                SELECT CreatedDate
                FROM TAG_CollaborationComment__c
                WHERE Id = :beforeCommentId AND TAG_Collaboration__c = :collaborationId
                WITH USER_MODE
            ];
            if (cursors.isEmpty()) {
                throw new AuraHandledException(
                    'The previous comment is unavailable. Refresh the comments and try again.'
                );
            }
            beforeDate = cursors[0].CreatedDate;
        }

        CommentsPage page = new CommentsPage();
        if (beforeCommentId == null) {
            page.comments = [
                SELECT Id, TAG_Body__c, CreatedBy.Name, CreatedDate
                FROM TAG_CollaborationComment__c
                WHERE TAG_Collaboration__c = :collaborationId
                WITH USER_MODE
                ORDER BY CreatedDate DESC, Id DESC
                LIMIT 51
            ];
        } else {
            page.comments = [
                SELECT Id, TAG_Body__c, CreatedBy.Name, CreatedDate
                FROM TAG_CollaborationComment__c
                WHERE
                    TAG_Collaboration__c = :collaborationId
                    AND (CreatedDate < :beforeDate
                    OR (CreatedDate = :beforeDate
                    AND Id < :beforeCommentId))
                WITH USER_MODE
                ORDER BY CreatedDate DESC, Id DESC
                LIMIT 51
            ];
        }
        page.hasMore = page.comments.size() > 50;
        if (page.hasMore) {
            page.comments.remove(50);
        }
        return page;
    }

    @AuraEnabled
    public static void addComment(Id collaborationId, String body) {
        if (String.isBlank(body) || body.trim().length() > 4000) {
            throw new AuraHandledException('Enter a comment between 1 and 4,000 characters.');
        }
        requireCollaboration(collaborationId);
        TAG_CollaborationComment__c comment = new TAG_CollaborationComment__c(
            TAG_Collaboration__c = collaborationId,
            TAG_Body__c = body.trim()
        );
        try {
            insert as user comment;
        } catch (DmlException e) {
            throw new AuraHandledException('Unable to post the comment: ' + e.getDmlMessage(0));
        } catch (SecurityException e) {
            throw new AuraHandledException('You do not have permission to post comments on this Collaboration.');
        }
    }

    private static void requireCollaboration(Id collaborationId) {
        if (collaborationId == null || collaborationId.getSObjectType() != Collaboration__c.SObjectType) {
            throw new AuraHandledException('A Collaboration record is required.');
        }
        List<Collaboration__c> collaborations = [
            SELECT Id
            FROM Collaboration__c
            WHERE Id = :collaborationId
            WITH USER_MODE
        ];
        if (collaborations.isEmpty()) {
            throw new AuraHandledException('The Collaboration record is unavailable or you do not have access.');
        }
    }
}
