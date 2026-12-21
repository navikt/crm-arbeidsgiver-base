import { createElement } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { getRecord } from 'lightning/uiRecordApi';
import TagCollaborationParticipants from 'c/tagCollaborationParticipants';
import getParticipants from '@salesforce/apex/TAG_CollaborationParticipantsController.getParticipants';
import getTeamMemberUserIds from '@salesforce/apex/TAG_CollaborationParticipantsController.getTeamMemberUserIds';
import addParticipant from '@salesforce/apex/TAG_CollaborationParticipantsController.addParticipant';
import addNavParticipant from '@salesforce/apex/TAG_CollaborationParticipantsController.addNavParticipant';
import removeParticipant from '@salesforce/apex/TAG_CollaborationParticipantsController.removeParticipant';

jest.mock(
    '@salesforce/apex/TAG_CollaborationParticipantsController.getParticipants',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/wire-service-jest-util');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);
jest.mock(
    '@salesforce/apex/TAG_CollaborationParticipantsController.getTeamMemberUserIds',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/wire-service-jest-util');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);
jest.mock(
    '@salesforce/apex/TAG_CollaborationParticipantsController.addNavParticipant',
    () => ({ default: jest.fn() }),
    {
        virtual: true
    }
);
jest.mock('@salesforce/apex/TAG_CollaborationParticipantsController.addParticipant', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock(
    '@salesforce/apex/TAG_CollaborationParticipantsController.removeParticipant',
    () => ({ default: jest.fn() }),
    {
        virtual: true
    }
);

const collaborationId = 'a01000000000001AAA';
const accountId = '001000000000001AAA';
const contactId = '003000000000001AAA';
const participant = { Id: 'a02000000000001AAA', Name: 'Old name', Contact__r: { Name: 'Contact name' } };
const flushUpdates = async () => {
    await Promise.resolve();
    await Promise.resolve();
    await Promise.resolve();
};

async function render(relatedAccountId, participants = []) {
    const element = createElement('c-tag-collaboration-participants', { is: TagCollaborationParticipants });
    element.recordId = collaborationId;
    document.body.appendChild(element);
    getRecord.emit({ fields: { TAG_Account__c: { value: relatedAccountId } } });
    getParticipants.emit(participants);
    await flushUpdates();
    return element.shadowRoot;
}

describe('participants on a collaboration', () => {
    afterEach(() => {
        document.body.replaceChildren();
        addParticipant.mockReset();
        addNavParticipant.mockReset();
        removeParticipant.mockReset();
        refreshApex.mockReset();
    });

    it('restricts the separate Nav picker to account team users and adds the selected user as a pill', async () => {
        const userId = '005000000000001AAA';
        const navParticipant = {
            Id: 'a02000000000002AAA',
            Name: 'Old name',
            User__c: userId,
            User__r: { Name: 'Nav user' }
        };
        addNavParticipant.mockResolvedValue();
        refreshApex.mockImplementation(() => {
            getParticipants.emit([participant, navParticipant]);
            return Promise.resolve();
        });
        const root = await render(accountId, [participant]);
        expect(getTeamMemberUserIds.getLastConfig()).toEqual({ accountId });
        getTeamMemberUserIds.emit([userId]);
        await flushUpdates();

        const [contactPicker, navPicker] = root.querySelectorAll('lightning-record-picker');
        expect(contactPicker.objectApiName).toBe('Contact');
        expect(navPicker.objectApiName).toBe('User');
        expect(navPicker.label).toBe('Deltakere fra Nav');
        expect(navPicker.placeholder).toBe('Søk etter deltakere fra Nav');
        expect(navPicker.filter.criteria).toEqual([{ fieldPath: 'Id', operator: 'in', value: [userId] }]);

        navPicker.dispatchEvent(new CustomEvent('change', { detail: { recordId: userId } }));
        await flushUpdates();

        expect(addNavParticipant).toHaveBeenCalledWith({ collaborationId, userId });
        const company = root.querySelector('section[aria-label="Deltakere fra bedriften"]');
        const nav = root.querySelector('section[aria-label="Deltakere fra Nav"]');
        expect(Array.from(company.querySelectorAll('lightning-pill'), (pill) => pill.label)).toEqual(['Contact name']);
        expect(Array.from(nav.querySelectorAll('lightning-pill'), (pill) => pill.label)).toEqual(['Nav user']);
    });

    it('keeps saved Nav pills in their section even when the account team is empty', async () => {
        const root = await render(accountId, [
            { Id: 'a02000000000002AAA', Name: 'Saved Nav user', User__c: '005000000000001AAA' }
        ]);
        getTeamMemberUserIds.emit([]);
        await flushUpdates();

        expect(root.querySelectorAll('lightning-record-picker')).toHaveLength(1);
        const nav = root.querySelector('section[aria-label="Deltakere fra Nav"]');
        expect(nav.querySelector('lightning-pill').label).toBe('Saved Nav user');
        expect(root.textContent).toContain('Ingen deltakere fra Nav i arbeidsgiverens kontoteam.');
    });

    it('filters contact search to the account and refreshes the pills after selecting a contact', async () => {
        addParticipant.mockResolvedValue();
        refreshApex.mockImplementation(() => {
            getParticipants.emit([participant]);
            return Promise.resolve();
        });
        const root = await render(accountId);
        const picker = root.querySelector('lightning-record-picker');
        expect(picker.filter.criteria).toEqual([{ fieldPath: 'AccountId', operator: 'eq', value: accountId }]);

        picker.dispatchEvent(new CustomEvent('change', { detail: { recordId: contactId } }));
        await flushUpdates();

        expect(addParticipant).toHaveBeenCalledWith({ collaborationId, contactId });
        expect(root.querySelector('lightning-pill').label).toBe('Contact name');
    });

    it('removes the participant by its junction record id, even without an account on the collaboration', async () => {
        removeParticipant.mockResolvedValue();
        refreshApex.mockImplementation(() => {
            getParticipants.emit([]);
            return Promise.resolve();
        });
        const root = await render(null, [participant]);
        expect(root.querySelector('lightning-record-picker')).toBeNull();

        root.querySelector('lightning-pill').dispatchEvent(new CustomEvent('remove'));
        await flushUpdates();

        expect(removeParticipant).toHaveBeenCalledWith({ collaborationId, participantId: participant.Id });
        expect(root.querySelector('lightning-pill')).toBeNull();
    });

    it('keeps the pill and shows an error when removal fails', async () => {
        removeParticipant.mockRejectedValue({ body: { message: 'Ingen tilgang' } });
        const root = await render(accountId, [participant]);
        root.querySelector('lightning-pill').dispatchEvent(new CustomEvent('remove'));
        await flushUpdates();

        expect(root.querySelector('[role="alert"]').textContent).toBe('Ingen tilgang');
        expect(root.querySelector('lightning-pill').name).toBe(participant.Id);
        expect(refreshApex).not.toHaveBeenCalled();
    });
});
