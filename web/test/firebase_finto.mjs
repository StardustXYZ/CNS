// Firebase's code for the tests of the pages: what they write is kept in ``finto.writes``. With
// ``finto.offline`` the answer never comes, as Firestore does until the phone is online again.
export const finto = { writes: [], offline: false, refuse: null, onUser: null, watchers: {} };

const answer = (write) => {
    finto.writes.push(write);
    if (finto.refuse) return Promise.reject(finto.refuse);
    return finto.offline ? new Promise(() => {}) : Promise.resolve();
};

export const initializeApp = () => ({});
export const getAuth = () => ({ currentUser: null });
export const onAuthStateChanged = (_auth, onUser) => { finto.onUser = onUser; };
export const initializeFirestore = () => ({});
export const persistentLocalCache = () => ({});
export const persistentMultipleTabManager = () => ({});
export const doc = (_db, ...path) => path.join("/");
export const collection = (_db, path) => path;
export const query = (path) => path;
export const orderBy = () => null;
export const limit = () => null;
export const onSnapshot = (path, onData, onError) => { finto.watchers[path] = { onData, onError }; return () => {}; };
export const getDoc = async () => ({ exists: () => false, data: () => null });
export const deleteDoc = (path) => answer(["delete", path]);
export const updateDoc = (path, ...args) => answer(["update", path, ...args]);
export const setDoc = (path, fields) => answer(["set", path, fields]);
export const writeBatch = () => {
    const paths = [];
    return { set: (path) => paths.push(path), delete: (path) => paths.push(path), commit: () => answer(["batch", ...paths]) };
};
export const deleteField = () => null;
export class FieldPath { constructor(...parts) { this.parts = parts; } }
