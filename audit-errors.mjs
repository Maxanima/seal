export class Rejected extends Error { constructor(message){super(message);this.code='MS_REJECTED';} }
export const isAporiaRejection=e=>e instanceof Error && ['blocked passage','no moves','door unavailable','matching key required','portal unavailable','fate unavailable','unknown action','invalid action'].includes(e.message) && !e.code;
