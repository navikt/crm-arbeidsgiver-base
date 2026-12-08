import { createElement } from 'lwc';
import TagCustomComments from 'c/tagCustomComments';
import getComments from '@salesforce/apex/TAG_CustomCommentsController.getComments';
import addComment from '@salesforce/apex/TAG_CustomCommentsController.addComment';

jest.mock('@salesforce/apex/TAG_CustomCommentsController.getComments', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/TAG_CustomCommentsController.addComment', () => ({ default: jest.fn() }), {
    virtual: true
});

const recordId = 'a01000000000001AAA';
const comment = {
    Id: 'a02000000000001AAA',
    TAG_Body__c: 'A comment\nWith another line <script>alert("text")</script>',
    CreatedBy: { Name: 'Test Author' },
    CreatedDate: '2026-12-03T10:00:00.000Z'
};
const flushPromises = async () => {
    await Promise.resolve();
    await Promise.resolve();
    await Promise.resolve();
};

function mount(id = recordId) {
    const element = createElement('c-tag-custom-comments', { is: TagCustomComments });
    element.recordId = id;
    document.body.appendChild(element);
    return element;
}

function button(element, label) {
    return [...element.shadowRoot.querySelectorAll('lightning-button')].find((item) => item.label === label);
}

async function enterComment(element, value) {
    const input = element.shadowRoot.querySelector('lightning-textarea');
    input.value = value;
    input.dispatchEvent(new CustomEvent('change'));
    await flushPromises();
    return input;
}

describe('c-tag-custom-comments', () => {
    beforeEach(() => {
        getComments.mockResolvedValue({ comments: [], hasMore: false });
        addComment.mockResolvedValue(undefined);
    });

    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.resetAllMocks();
    });

    it('renders the author, date and multiline comment as plain text', async () => {
        getComments.mockResolvedValue({ comments: [comment], hasMore: false });
        const element = mount();
        await flushPromises();

        expect(getComments).toHaveBeenCalledWith({ collaborationId: recordId, beforeCommentId: null });
        expect(element.shadowRoot.querySelector('article').textContent).toContain('Test Author');
        expect(element.shadowRoot.querySelector('.comment-body').textContent).toBe(comment.TAG_Body__c);
        expect(element.shadowRoot.querySelector('lightning-formatted-date-time').value).toBe(comment.CreatedDate);
        expect(element.shadowRoot.querySelector('script')).toBeNull();
    });

    it('posts a trimmed comment, clears the composer and reloads the feed', async () => {
        const element = mount();
        await flushPromises();
        const input = await enterComment(element, '  New comment  ');
        input.reportValidity = jest.fn().mockReturnValue(true);
        getComments.mockResolvedValue({ comments: [{ ...comment, TAG_Body__c: 'New comment' }], hasMore: false });

        button(element, 'Post comment').click();
        await flushPromises();

        expect(addComment).toHaveBeenCalledWith({ collaborationId: recordId, body: 'New comment' });
        expect(input.value).toBe('');
        expect(element.shadowRoot.querySelector('.comment-body').textContent).toBe('New comment');
    });

    it('rejects whitespace and invalid input without calling Apex', async () => {
        const element = mount();
        await flushPromises();
        await enterComment(element, ' \n ');
        expect(button(element, 'Post comment').disabled).toBe(true);

        const input = await enterComment(element, 'x'.repeat(4001));
        input.reportValidity = jest.fn().mockReturnValue(false);
        button(element, 'Post comment').click();
        await flushPromises();

        expect(addComment).not.toHaveBeenCalled();
    });

    it('retains the draft and displays a posting error', async () => {
        addComment.mockRejectedValue({ body: { message: 'Insufficient access' } });
        const element = mount();
        await flushPromises();
        const input = await enterComment(element, 'Keep this draft');
        input.reportValidity = jest.fn().mockReturnValue(true);
        button(element, 'Post comment').click();
        await flushPromises();

        expect(input.value).toBe('Keep this draft');
        expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toContain('Insufficient access');
        expect(getComments).toHaveBeenCalledTimes(1);
    });

    it('appends older comments using the last comment as cursor', async () => {
        getComments.mockResolvedValueOnce({ comments: [comment], hasMore: true });
        const element = mount();
        await flushPromises();
        getComments.mockResolvedValueOnce({
            comments: [{ ...comment, Id: 'a02000000000002AAA', TAG_Body__c: 'Older comment' }],
            hasMore: false
        });
        button(element, 'Load older comments').click();
        await flushPromises();

        expect(getComments).toHaveBeenLastCalledWith({
            collaborationId: recordId,
            beforeCommentId: comment.Id
        });
        expect(element.shadowRoot.querySelectorAll('article')).toHaveLength(2);
        expect(button(element, 'Load older comments')).toBeUndefined();
    });

    it('shows loading errors and allows a refresh retry', async () => {
        getComments.mockRejectedValueOnce({ body: { message: 'Access denied' } });
        const element = mount();
        await flushPromises();
        expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toContain('Access denied');
        expect(element.shadowRoot.textContent).not.toContain('No comments yet.');

        element.shadowRoot.querySelector('lightning-button-icon').click();
        await flushPromises();
        expect(element.shadowRoot.querySelector('[role="alert"]')).toBeNull();
        expect(element.shadowRoot.textContent).toContain('No comments yet.');
    });

    it('prevents duplicate submissions while a post is pending', async () => {
        let finishPost;
        addComment.mockReturnValue(new Promise((resolve) => (finishPost = resolve)));
        const element = mount();
        await flushPromises();
        const input = await enterComment(element, 'Post once');
        input.reportValidity = jest.fn().mockReturnValue(true);
        button(element, 'Post comment').click();
        button(element, 'Post comment').click();
        await flushPromises();

        expect(addComment).toHaveBeenCalledTimes(1);
        expect(input.disabled).toBe(true);
        finishPost();
        await flushPromises();
    });

    it('does not request comments without a record context', async () => {
        const element = mount(null);
        await flushPromises();
        expect(getComments).not.toHaveBeenCalled();
        expect(button(element, 'Post comment').disabled).toBe(true);
        expect(element.shadowRoot.textContent).toContain('Open a Collaboration record');
    });

    it('does not restore a saved draft when refreshing the feed fails', async () => {
        const element = mount();
        await flushPromises();
        const input = await enterComment(element, 'Already saved');
        input.reportValidity = jest.fn().mockReturnValue(true);
        getComments.mockRejectedValueOnce({ body: { message: 'Refresh failed' } });
        button(element, 'Post comment').click();
        await flushPromises();

        expect(addComment).toHaveBeenCalledTimes(1);
        expect(input.value).toBe('');
        expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toContain('Unable to load comments.');
        expect(button(element, 'Post comment').disabled).toBe(true);
    });

    it('ignores a stale response after navigating to another Collaboration', async () => {
        let finishFirstLoad;
        getComments.mockReturnValueOnce(new Promise((resolve) => (finishFirstLoad = resolve)));
        const element = mount();
        element.recordId = 'a01000000000002AAA';
        await flushPromises();
        finishFirstLoad({ comments: [comment], hasMore: true });
        await flushPromises();

        expect(element.shadowRoot.querySelectorAll('article')).toHaveLength(0);
        expect(element.shadowRoot.textContent).toContain('No comments yet.');
    });
});
