@IsTest
private class TAG_CustomCommentsController_Test {
   /* @TestSetup
    static void setup() {
        TAG_TestDataFactory.createUserWithPermset('Comment author', new List<String>{ 'Arbeidsgiver_base', 'Arbeidsgiver_Samarbeid' });
        User author = [SELECT Id FROM User WHERE LastName = 'Comment author' LIMIT 1];
        PermissionSet commentPermissions = new PermissionSet(
            Name = 'CustomCommentsTest',
            Label = 'Custom Comments Test'
        );
        insert commentPermissions;
        insert new ObjectPermissions(
            ParentId = commentPermissions.Id,
            SObjectType = 'TAG_CollaborationComment__c',
            PermissionsRead = true,
            PermissionsCreate = true
        );
        insert new FieldPermissions(
            ParentId = commentPermissions.Id,
            SObjectType = 'TAG_CollaborationComment__c',
            Field = 'TAG_CollaborationComment__c.TAG_Body__c',
            PermissionsRead = true,
            PermissionsEdit = true
        );
        insert new PermissionSetAssignment(AssigneeId = author.Id, PermissionSetId = commentPermissions.Id);
        System.runAs(author) {
            insert new List<Collaboration__c>{
                new Collaboration__c(Name = 'Comment test'),
                new Collaboration__c(Name = 'Other collaboration')
            };
        }
    }

    @IsTest
    static void savesCommentWithAuthorAndDate() {
        User author = [SELECT Id, Name FROM User WHERE LastName = 'Comment author' LIMIT 1];
        Collaboration__c collaboration = [SELECT Id FROM Collaboration__c WHERE Name = 'Comment test' LIMIT 1];
        System.runAs(author) {
            Test.startTest();
            TAG_CustomCommentsController.addComment(collaboration.Id, '  First comment\nSecond line  ');
            TAG_CustomCommentsController.CommentsPage page = TAG_CustomCommentsController.getComments(
                collaboration.Id,
                null
            );
            Test.stopTest();
            Assert.areEqual(1, page.comments.size());
            Assert.areEqual('First comment\nSecond line', page.comments[0].TAG_Body__c);
            Assert.areEqual(author.Name, page.comments[0].CreatedBy.Name);
            Assert.isNotNull(page.comments[0].CreatedDate);
            Assert.isFalse(page.hasMore);
        }
    }

    @IsTest
    static void paginatesWithoutLosingCommentsWithIdenticalDates() {
        User author = [SELECT Id FROM User WHERE LastName = 'Comment author' LIMIT 1];
        Collaboration__c collaboration = [SELECT Id FROM Collaboration__c WHERE Name = 'Comment test' LIMIT 1];
        Collaboration__c other = [SELECT Id FROM Collaboration__c WHERE Name = 'Other collaboration' LIMIT 1];
        List<TAG_CollaborationComment__c> comments = new List<TAG_CollaborationComment__c>();
        for (Integer i = 0; i < 51; i++) {
            comments.add(
                new TAG_CollaborationComment__c(TAG_Collaboration__c = collaboration.Id, TAG_Body__c = 'Comment ' + i)
            );
        }
        insert comments;
        Datetime postedAt = System.now().addDays(-1);
        for (TAG_CollaborationComment__c comment : comments) {
            Test.setCreatedDate(comment.Id, postedAt);
        }
        Test.setCreatedDate(comments[0].Id, postedAt.addDays(-1));
        insert new TAG_CollaborationComment__c(TAG_Collaboration__c = other.Id, TAG_Body__c = 'Unrelated comment');

        System.runAs(author) {
            Test.startTest();
            TAG_CustomCommentsController.CommentsPage first = TAG_CustomCommentsController.getComments(
                collaboration.Id,
                null
            );
            TAG_CustomCommentsController.CommentsPage second = TAG_CustomCommentsController.getComments(
                collaboration.Id,
                first.comments[49].Id
            );
            Test.stopTest();
            Assert.areEqual(50, first.comments.size());
            Assert.isTrue(first.hasMore);
            Assert.areEqual(1, second.comments.size());
            Assert.isFalse(second.hasMore);
            Set<Id> loadedIds = new Set<Id>(new Map<Id, TAG_CollaborationComment__c>(first.comments).keySet());
            Assert.isFalse(loadedIds.contains(second.comments[0].Id));
            loadedIds.add(second.comments[0].Id);
            Assert.areEqual(new Map<Id, TAG_CollaborationComment__c>(comments).keySet(), loadedIds);
            Assert.areEqual(comments[0].Id, second.comments[0].Id);
        }
    }

    @IsTest
    static void validatesCommentLength() {
        User author = [SELECT Id FROM User WHERE LastName = 'Comment author' LIMIT 1];
        Id collaborationId = [SELECT Id FROM Collaboration__c WHERE Name = 'Comment test' LIMIT 1].Id;
        System.runAs(author) {
            for (String invalidBody : new List<String>{ null, '', ' \n\t ', 'x'.repeat(4001) }) {
                try {
                    TAG_CustomCommentsController.addComment(collaborationId, invalidBody);
                    Assert.fail('Invalid comments must be rejected');
                } catch (AuraHandledException e) {
                    Assert.areEqual(0, [SELECT COUNT() FROM TAG_CollaborationComment__c]);
                }
            }
            TAG_CustomCommentsController.addComment(collaborationId, 'x'.repeat(4000));
            Assert.areEqual(4000, [SELECT TAG_Body__c FROM TAG_CollaborationComment__c LIMIT 1].TAG_Body__c.length());
        }
    }

    @IsTest
    static void rejectsMissingParentAndUnrelatedCursor() {
        Id collaborationId = [SELECT Id FROM Collaboration__c WHERE Name = 'Comment test' LIMIT 1].Id;
        Id otherId = [SELECT Id FROM Collaboration__c WHERE Name = 'Other collaboration' LIMIT 1].Id;
        TAG_CollaborationComment__c unrelated = new TAG_CollaborationComment__c(
            TAG_Collaboration__c = otherId,
            TAG_Body__c = 'Other comment'
        );
        insert unrelated;
        try {
            TAG_CustomCommentsController.getComments(null, null);
            Assert.fail('A parent record is required');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e);
        }
        try {
            TAG_CustomCommentsController.getComments(collaborationId, unrelated.Id);
            Assert.fail('A cursor from another collaboration must be rejected');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e);
        }
    }

    @IsTest
    static void enforcesObjectPermissions() {
        User denied = TAG_TestDataFactory.createStandardUser('No comment access');
        Id collaborationId = [SELECT Id FROM Collaboration__c WHERE Name = 'Comment test' LIMIT 1].Id;
        System.runAs(denied) {
            try {
                TAG_CustomCommentsController.getComments(collaborationId, null);
                Assert.fail('Reading without permission must fail');
            } catch (QueryException e) {
                Assert.isNotNull(e);
            } catch (AuraHandledException e) {
                Assert.isNotNull(e);
            }
            try {
                TAG_CustomCommentsController.addComment(collaborationId, 'Not permitted');
                Assert.fail('Posting without permission must fail');
            } catch (QueryException e) {
                Assert.isNotNull(e);
            } catch (AuraHandledException e) {
                Assert.isNotNull(e);
            }
        }
        Assert.areEqual(0, [SELECT COUNT() FROM TAG_CollaborationComment__c]);
    } */
}
