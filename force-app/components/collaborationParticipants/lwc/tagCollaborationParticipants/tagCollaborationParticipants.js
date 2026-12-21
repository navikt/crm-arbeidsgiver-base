import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { getFieldValue, getRecord } from 'lightning/uiRecordApi';
import ACCOUNT_FIELD from '@salesforce/schema/Collaboration__c.TAG_Account__c';
import getParticipants from '@salesforce/apex/TAG_CollaborationParticipantsController.getParticipants';
import getTeamMemberUserIds from '@salesforce/apex/TAG_CollaborationParticipantsController.getTeamMemberUserIds';
import addParticipant from '@salesforce/apex/TAG_CollaborationParticipantsController.addParticipant';
import addNavParticipant from '@salesforce/apex/TAG_CollaborationParticipantsController.addNavParticipant';
import removeParticipant from '@salesforce/apex/TAG_CollaborationParticipantsController.removeParticipant';

export default class TagCollaborationParticipants extends LightningElement {
    @api recordId;
    isSaving = false;
    actionError;

    @wire(getRecord, { recordId: '$recordId', fields: [ACCOUNT_FIELD] })
    collaboration;

    @wire(getParticipants, { collaborationId: '$recordId' })
    participantResult;

    @wire(getTeamMemberUserIds, { accountId: '$teamAccountId' })
    teamResult;

    get accountId() {
        return getFieldValue(this.collaboration?.data, ACCOUNT_FIELD);
    }

    get contactFilter() {
        return {
            criteria: [{ fieldPath: 'AccountId', operator: 'eq', value: this.accountId }]
        };
    }

    get teamAccountId() {
        return this.accountId || undefined;
    }

    get navFilter() {
        const userIds = this.teamResult?.data;
        return userIds?.length ? { criteria: [{ fieldPath: 'Id', operator: 'in', value: userIds }] } : undefined;
    }

    get isTeamLoading() {
        return !this.teamResult?.data;
    }

    get teamLoadError() {
        return this.teamResult?.error;
    }

    get isLoading() {
        return !this.loadError && (!this.collaboration?.data || !this.participantResult?.data);
    }

    get loadError() {
        return this.collaboration?.error || this.participantResult?.error;
    }

    get pills() {
        return (this.participantResult?.data ?? []).map((participant) => ({
            id: participant.Id,
            label: (participant.User__c ? participant.User__r?.Name : participant.Contact__r?.Name) ?? participant.Name,
            isNavParticipant: Boolean(participant.User__c)
        }));
    }

    get companyPills() {
        return this.pills.filter((pill) => !pill.isNavParticipant);
    }

    get navPills() {
        return this.pills.filter((pill) => pill.isNavParticipant);
    }

    get noParticipants() {
        return !this.participantResult?.data?.length;
    }

    get hasNoAccount() {
        return !this.accountId;
    }

    handleContactChange(event) {
        const contactId = event.detail.recordId;
        if (!contactId || this.isSaving) {
            return;
        }
        event.target.clearSelection();
        this.saveParticipant(
            addParticipant({ collaborationId: this.recordId, contactId }),
            'Kunne ikke legge til deltakeren.'
        );
    }

    handlePickerError() {
        this.actionError = 'Kunne ikke søke etter kontakter.';
    }

    handleNavChange(event) {
        const userId = event.detail.recordId;
        if (!userId || this.isSaving) {
            return;
        }
        event.target.clearSelection();
        this.saveParticipant(
            addNavParticipant({ collaborationId: this.recordId, userId }),
            'Kunne ikke legge til deltakeren fra Nav.'
        );
    }

    handleNavPickerError() {
        this.actionError = 'Kunne ikke søke etter deltakere fra Nav.';
    }

    handleRemove(event) {
        event.preventDefault();
        if (this.isSaving) {
            return;
        }
        this.saveParticipant(
            removeParticipant({ collaborationId: this.recordId, participantId: event.currentTarget.name }),
            'Kunne ikke fjerne deltakeren.'
        );
    }

    async saveParticipant(operation, errorMessage) {
        this.isSaving = true;
        this.actionError = undefined;
        try {
            await operation;
        } catch (error) {
            this.actionError = error?.body?.message || errorMessage;
            this.isSaving = false;
            return;
        }
        try {
            await refreshApex(this.participantResult);
        } catch {
            this.actionError = 'Endringen ble lagret, men deltakerlisten kunne ikke oppdateres. Last siden på nytt.';
        } finally {
            this.isSaving = false;
        }
    }
}
