/**
 * Script to create a test user in scratch org.
 */

static final String PERMISSION_SET_NAMES = 'ArbeidsgiverStillinger,Arbeidsgiver_DialogueMeetings,Arbeidsgiver_Henvendelser,Arbeidsgiver_Kampanje,Arbeidsgiver_Kandidatutfall,Arbeidsgiver_NavApp,Arbeidsgiver_Samarbeid,Arbeidsgiver_Sykefravaer,Arbeidsgiver_Workfare,Arbeidsgiver_arenaActivity,Arbeidsgiver_base,Arbeidsgiver_contract,Arbeidsgiver_opportunity';
static final String FIRST_NAME = 'Sølvi';
static final String LAST_NAME = 'Normalbakke';
static final String USERNAME = 'poag_test@example.com';

Profile userProfile = [
        SELECT Id, Name
        FROM Profile
        WHERE Name = 'Standard User'
        LIMIT 1
    ];
UserRole userRole = [SELECT Id, DeveloperName FROM UserRole WHERE DeveloperName = 'PO_Arbeidsgiver' LIMIT 1];

List<User> existingUser = [SELECT FirstName, LastName,Alias,Email, Username, Profile.Name, UserRole.DeveloperName, TimeZoneSidKey, EmailEncodingKey, LanguageLocaleKey, Region__c, CRM_MarketRegion__c, Department, CompanyName FROM User WHERE Username = :USERNAME LIMIT 1];

User testUser = new User(
    FirstName = FIRST_NAME,
    LastName = LAST_NAME,
    Alias = 'tuser',
    Email = USERNAME,
    Username = USERNAME,
    ProfileId = userProfile.Id,
    TimeZoneSidKey = 'Europe/Paris',
    LocaleSidKey = 'no_NO',
    EmailEncodingKey = 'UTF-8',
    LanguageLocaleKey = 'no',
    Region__c = 'Oslo',
    CRM_MarketRegion__c = 'Øst', 
    Department = '0303',
    CompanyName = 'Nav Alna',
    UserRoleId = userRole.Id
);
if (existingUser.isEmpty()) {
    insert testUser;
    List<PermissionSetAssignment> psaList = new List<PermissionSetAssignment>();
 for(PermissionSet permSet:[
                SELECT Id, Name
                FROM PermissionSet
                WHERE Name IN :PERMISSION_SET_NAMES.split(',')
                LIMIT 100
            ]) {
    psaList.add(new PermissionSetAssignment(
                        AssigneeId = testUser.Id,
                        PermissionSetId = permSet.Id
                    ));
}
insert psaList;
} else {
    testUser.Id = existingUser[0].Id;
    update testUser;
}

