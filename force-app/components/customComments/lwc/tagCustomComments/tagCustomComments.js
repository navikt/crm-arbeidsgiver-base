import { LightningElement, api } from 'lwc';
import getComments from '@salesforce/apex/TAG_CustomCommentsController.getComments';
import addComment from '@salesforce/apex/TAG_CustomCommentsController.addComment';

export default class TagCustomComments extends LightningElement {
    _recordId;
    requestId = 0;
    comments = [];
    draft = '';
    hasMore = false;
    isLoading = false;
    isSaving = false;
    loadError;
    saveError;

    @api
    get recordId() {
        return this._recordId;
    }

    set recordId(value) {
        if (value === this._recordId) {
            return;
        }
        this._recordId = value;
        this.requestId += 1;
        this.comments = [];
        this.draft = '';
        this.hasMore = false;
        this.loadError = undefined;
        this.saveError = undefined;
        this.isLoading = false;
        if (this.isConnected && value) {
            this.loadComments();
        }
    }

    connectedCallback() {
        if (this.recordId) {
            this.loadComments();
        }
    }

    get composerDisabled() {
        return !this.recordId || this.isSaving;
    }

    get postDisabled() {
        return this.composerDisabled || this.isLoading || !this.draft.trim();
    }

    get busy() {
        return this.isLoading || this.isSaving;
    }

    get refreshDisabled() {
        return !this.recordId || this.busy;
    }

    get showEmpty() {
        return this.recordId && !this.isLoading && !this.loadError && this.comments.length === 0;
    }

    get missingRecord() {
        return !this.recordId;
    }

    handleChange(event) {
        this.draft = event.target.value;
    }

    handleRefresh() {
        this.loadComments();
    }

    handleLoadMore() {
        this.loadComments(true);
    }

    async loadComments(append = false) {
        const requestId = ++this.requestId;
        this.isLoading = true;
        this.loadError = undefined;
        try {
            const page = await getComments({
                collaborationId: this.recordId,
                beforeCommentId: append ? this.comments[this.comments.length - 1].Id : null
            });
            if (requestId === this.requestId) {
                this.comments = append ? [...this.comments, ...page.comments] : page.comments;
                this.hasMore = page.hasMore;
            }
        } catch (error) {
            if (requestId === this.requestId) {
                this.loadError = 'Unable to load comments. ' + this.errorMessage(error);
            }
        } finally {
            if (requestId === this.requestId) {
                this.isLoading = false;
            }
        }
    }

    async handlePost() {
        const input = this.template.querySelector('lightning-textarea');
        if (this.postDisabled || !input.reportValidity()) {
            return;
        }
        const collaborationId = this.recordId;
        this.isSaving = true;
        this.saveError = undefined;
        try {
            await addComment({ collaborationId, body: this.draft.trim() });
        } catch (error) {
            if (collaborationId === this.recordId) {
                this.saveError = 'Unable to post comment. ' + this.errorMessage(error);
            }
            return;
        } finally {
            this.isSaving = false;
        }
        if (collaborationId === this.recordId) {
            this.draft = '';
            await this.loadComments();
        }
    }

    errorMessage(error) {
        return error.body?.message || error.message || 'An unexpected error occurred. Please try again.';
    }
}
