import AsyncStorage from '@react-native-async-storage/async-storage';
import { Image } from 'expo-image';
import * as MediaLibrary from 'expo-media-library';
import * as MediaLibraryLegacy from 'expo-media-library/legacy';
import React, { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import {
  ActivityIndicator,
  AppState,
  Alert,
  Animated,
  Dimensions,
  FlatList,
  Linking,
  PanResponder,
  Platform,
  SafeAreaView,
  StatusBar,
  StyleSheet,
  Text,
  TouchableOpacity,
  View,
} from 'react-native';

const KEEP_KEY = 'swipeclean.kept.v1';
const { width: SCREEN_WIDTH, height: SCREEN_HEIGHT } = Dimensions.get('window');
const STRINGS = {
  tr: {
    title: 'SwipeClean', subtitle: 'Ekran görüntülerini hızlıca ayıkla', permissionTitle: 'Fotoğraflarına erişim gerekli',
    permissionBody: 'Ekran görüntülerini göstermek ve seçtiklerini senin onayınla silebilmek için fotoğraf erişimi gerekiyor.',
    allow: 'Fotoğraflara izin ver', settings: 'Ayarları aç', limited: 'Sınırlı erişim açık', edit: 'Fotoğraf seçimini düzenle',
    loading: 'Ekran görüntüleri yükleniyor…', emptyTitle: 'Galerin tertemiz ✨', emptyBody: 'Erişilebilir ekran görüntüsü bulunamadı.',
    refresh: 'Yenile', progress: 'İncelenen', selected: 'Silinecek', keep: 'SAKLA', delete: 'SİL', undo: 'Geri al', finish: 'Bitir',
    noDate: 'Tarih bilinmiyor', review: 'Son bir kez gözden geçir', reviewBody: Platform.OS === 'ios' ? 'Devam ettiğinde iOS silme onayı gösterecek.' : 'Devam ettiğinde Android fotoğraf silme onayı gösterecek.',
    back: 'Kartlara dön', remove: 'Listeden çıkar', deleteCount: 'Sil', emptyDelete: 'Silmek için seçtiğin ekran görüntüsü yok.',
    confirmTitle: 'Ekran görüntüleri silinsin mi?', confirmBody: 'iOS bir kez daha onay isteyecek.', cancel: 'Vazgeç', confirm: 'Devam et',
    summary: 'Temizlik tamamlandı', summaryBody: 'Ekran görüntüsü silindi', done: 'Bitti', deleteError: 'Silme tamamlanmadı. Fotoğraf iznini kontrol edip tekrar dene.',
    language: 'EN', sizeUnavailable: 'Dosya boyutu bilgisi iPhone’dan alınamıyor',
  },
  en: {
    title: 'SwipeClean', subtitle: 'Sort screenshots in a few swipes', permissionTitle: 'Photo access is needed',
    permissionBody: 'Photo access lets SwipeClean show screenshots and delete only the ones you approve.',
    allow: 'Allow photo access', settings: 'Open Settings', limited: 'Limited access is on', edit: 'Edit photo selection',
    loading: 'Loading screenshots…', emptyTitle: 'Your gallery is clear ✨', emptyBody: 'No accessible screenshots were found.',
    refresh: 'Refresh', progress: 'Reviewed', selected: 'To delete', keep: 'KEEP', delete: 'DELETE', undo: 'Undo', finish: 'Finish',
    noDate: 'Date unavailable', review: 'Review before deleting', reviewBody: Platform.OS === 'ios' ? 'iOS will ask you to confirm before deleting.' : 'Android will ask you to confirm before deleting.',
    back: 'Back to cards', remove: 'Remove from list', deleteCount: 'Delete', emptyDelete: 'No screenshots selected for deletion.',
    confirmTitle: 'Delete screenshots?', confirmBody: 'iOS will ask for one more confirmation.', cancel: 'Cancel', confirm: 'Continue',
    summary: 'Cleanup complete', summaryBody: 'screenshots deleted', done: 'Done', deleteError: 'Deletion did not finish. Check photo access and try again.',
    language: 'TR', sizeUnavailable: 'File size is not exposed by the iPhone photo API',
  },
};

function formatDate(timestamp, language) {
  if (!timestamp) return STRINGS[language].noDate;
  return new Date(timestamp).toLocaleDateString(language === 'tr' ? 'tr-TR' : 'en-US', {
    year: 'numeric', month: 'short', day: 'numeric',
  });
}

function Button({ title, onPress, tone = 'default', disabled = false, compact = false }) {
  return (
    <TouchableOpacity
      accessibilityRole="button"
      disabled={disabled}
      onPress={onPress}
      style={[styles.button, compact && styles.compactButton, tone === 'green' && styles.greenButton,
        tone === 'red' && styles.redButton, disabled && styles.disabledButton]}
    >
      <Text style={[styles.buttonText, (tone === 'green' || tone === 'red') && styles.strongButtonText]}>{title}</Text>
    </TouchableOpacity>
  );
}

export default function App() {
  const [language, setLanguage] = useState('tr');
  const t = STRINGS[language];
  const [permission, setPermission] = useState(null);
  const [phase, setPhase] = useState('loading');
  const [items, setItems] = useState([]);
  const [index, setIndex] = useState(0);
  const [keptIds, setKeptIds] = useState(new Set());
  const [decisions, setDecisions] = useState([]);
  const [deleteIds, setDeleteIds] = useState(new Set());
  const [summaryCount, setSummaryCount] = useState(0);
  const [busy, setBusy] = useState(false);
  const position = useRef(new Animated.ValueXY()).current;
  const loadToken = useRef(0);

  const loadScreenshots = useCallback(async (providedPermission) => {
    const token = ++loadToken.current;
    setPhase('loading');
    try {
      const access = providedPermission ?? await MediaLibrary.getPermissionsAsync(false, ['photo']);
      setPermission(access);
      if (!access.granted) { setPhase('permission'); return; }

      const saved = await AsyncStorage.getItem(KEEP_KEY);
      const savedIds = new Set(saved ? JSON.parse(saved) : []);
      setKeptIds(savedIds);

      let album;
      if (Platform.OS === 'android') {
        const albums = await MediaLibraryLegacy.getAlbumsAsync();
        album = albums.find(entry => /screenshots?/i.test(entry.title));
        if (!album) {
          if (token === loadToken.current) {
            setItems([]);
            setIndex(0);
            setPhase('empty');
          }
          return;
        }
      }
      let page = await MediaLibraryLegacy.getAssetsAsync({
        first: 1000,
        ...(album ? { album } : {}),
        mediaType: MediaLibraryLegacy.MediaType.photo,
        ...(Platform.OS === 'ios' ? { mediaSubtypes: ['screenshot'] } : { resolveWithFullInfo: true }),
        sortBy: [[MediaLibraryLegacy.SortBy.creationTime, false]],
      });
      const ordered = [...page.assets];
      while (page.hasNextPage) {
        page = await MediaLibraryLegacy.getAssetsAsync({
          first: 1000,
          after: page.endCursor,
          ...(album ? { album } : {}),
          mediaType: MediaLibraryLegacy.MediaType.photo,
          ...(Platform.OS === 'ios' ? { mediaSubtypes: ['screenshot'] } : { resolveWithFullInfo: true }),
          sortBy: [[MediaLibraryLegacy.SortBy.creationTime, false]],
        });
        ordered.push(...page.assets);
      }
      const screenshotItems = ordered.map(asset => ({ asset, created: asset.creationTime }));
      const visible = screenshotItems.filter(({ asset }) => !savedIds.has(asset.id));
      if (token === loadToken.current) {
        setItems(visible);
        setIndex(0);
        setDecisions([]);
        setDeleteIds(new Set());
        setPhase(visible.length ? 'deck' : 'empty');
      }
    } catch (error) {
      if (token === loadToken.current) {
        setPhase('error');
        Alert.alert(t.title, error?.message || t.deleteError);
      }
    }
  }, [t.deleteError, t.title]);

  useEffect(() => {
    loadScreenshots();
    return () => { loadToken.current += 1; };
  }, [loadScreenshots]);

  useEffect(() => {
    const subscription = AppState.addEventListener('change', state => {
      if (state === 'active') {
        MediaLibrary.getPermissionsAsync(false, ['photo']).then(access => {
          setPermission(access);
          if (!access.granted) setPhase('permission');
          else if (phase === 'permission') loadScreenshots(access);
        });
      }
    });
    return () => subscription.remove();
  }, [loadScreenshots, phase]);

  const current = items[index];
  const deleteItems = useMemo(() => items.filter(({ asset }) => deleteIds.has(asset.id)), [items, deleteIds]);
  const progress = `${Math.min(index + (current ? 1 : 0), items.length)} / ${items.length}`;

  const requestPermission = async () => {
    try {
      const next = await MediaLibrary.requestPermissionsAsync(false, ['photo']);
      await loadScreenshots(next);
    } catch {
      Alert.alert(t.title, t.deleteError);
    }
  };

  const decide = useCallback(async (decision) => {
    if (!current || busy) return;
    setBusy(true);
    const entry = { id: current.asset.id, decision };
    const nextDecisions = [...decisions, entry].slice(-20);
    setDecisions(nextDecisions);
    if (decision === 'keep') {
      const nextKept = new Set(keptIds).add(current.asset.id);
      setKeptIds(nextKept);
      await AsyncStorage.setItem(KEEP_KEY, JSON.stringify([...nextKept]));
    } else {
      setDeleteIds(new Set(deleteIds).add(current.asset.id));
    }
    setIndex(value => value + 1);
    position.setValue({ x: 0, y: 0 });
    if (index + 1 >= items.length) setPhase('review');
    setBusy(false);
  }, [busy, current, decisions, deleteIds, index, items.length, keptIds, position]);

  const undo = async () => {
    const last = decisions[decisions.length - 1];
    if (!last) return;
    const next = new Set(last.decision === 'keep' ? [...keptIds].filter(id => id !== last.id) : keptIds);
    if (last.decision === 'keep') {
      setKeptIds(next);
      await AsyncStorage.setItem(KEEP_KEY, JSON.stringify([...next]));
    }
    if (last.decision === 'delete') {
      setDeleteIds(ids => { const updated = new Set(ids); updated.delete(last.id); return updated; });
    }
    setDecisions(decisions.slice(0, -1));
    setIndex(value => Math.max(0, value - 1));
    setPhase('deck');
  };

  const panResponder = useMemo(() => PanResponder.create({
    onMoveShouldSetPanResponder: (_, gesture) => Math.abs(gesture.dx) > 8 && Math.abs(gesture.dx) > Math.abs(gesture.dy),
    onPanResponderMove: Animated.event([null, { dx: position.x, dy: position.y }], { useNativeDriver: false }),
    onPanResponderRelease: (_, gesture) => {
      if (gesture.dx > SCREEN_WIDTH * 0.3) {
        Animated.timing(position, { toValue: { x: SCREEN_WIDTH * 1.3, y: gesture.dy }, duration: 180, useNativeDriver: false })
          .start(() => decide('keep'));
      } else if (gesture.dx < -SCREEN_WIDTH * 0.3) {
        Animated.timing(position, { toValue: { x: -SCREEN_WIDTH * 1.3, y: gesture.dy }, duration: 180, useNativeDriver: false })
          .start(() => decide('delete'));
      } else {
        Animated.spring(position, { toValue: { x: 0, y: 0 }, useNativeDriver: false }).start();
      }
    },
  }), [decide, position]);

  const confirmDelete = () => {
    if (!deleteItems.length) { setSummaryCount(0); setPhase('summary'); return; }
    Alert.alert(t.confirmTitle, t.confirmBody, [
      { text: t.cancel, style: 'cancel' },
      { text: t.confirm, style: 'destructive', onPress: async () => {
        try {
          setBusy(true);
          await MediaLibraryLegacy.deleteAssetsAsync(deleteItems.map(item => item.asset));
          setSummaryCount(deleteItems.length);
          setDeleteIds(new Set());
          setPhase('summary');
        } catch {
          Alert.alert(t.title, t.deleteError);
        } finally { setBusy(false); }
      } },
    ]);
  };

  const resetAfterSummary = async () => {
    setDecisions([]);
    setDeleteIds(new Set());
    await loadScreenshots();
  };

  const openLimitedPicker = async () => {
    try { await MediaLibrary.presentPermissionsPicker(['photo']); await loadScreenshots(); }
    catch { await Linking.openSettings(); }
  };

  const cardRotate = position.x.interpolate({ inputRange: [-SCREEN_WIDTH, 0, SCREEN_WIDTH], outputRange: ['-14deg', '0deg', '14deg'] });
  const keepOpacity = position.x.interpolate({ inputRange: [0, SCREEN_WIDTH * 0.25], outputRange: [0, 1], extrapolate: 'clamp' });
  const deleteOpacity = position.x.interpolate({ inputRange: [-SCREEN_WIDTH * 0.25, 0], outputRange: [1, 0], extrapolate: 'clamp' });

  return (
    <SafeAreaView style={styles.safe}>
      <StatusBar barStyle="light-content" backgroundColor="#111110" />
      <View style={styles.header}>
        <View style={styles.brandBlock}><View style={styles.brandMark}><Text style={styles.brandSpark}>✳</Text></View><View><Text style={styles.brand}>{t.title}</Text><Text style={styles.subtitle}>{t.subtitle}</Text></View></View>
        <TouchableOpacity accessibilityRole="button" onPress={() => setLanguage(language === 'tr' ? 'en' : 'tr')} style={styles.languageButton}>
          <Text style={styles.languageText}>{t.language}</Text>
        </TouchableOpacity>
      </View>

      {phase === 'loading' && <View style={styles.center}><ActivityIndicator size="large" color="#5d806b" /><Text style={styles.muted}>{t.loading}</Text></View>}

      {phase === 'permission' && <View style={styles.center}>
        <Text style={styles.emoji}>🖼️</Text><Text style={styles.pageTitle}>{t.permissionTitle}</Text>
        <Text style={styles.bodyText}>{t.permissionBody}</Text>
        <Button title={permission?.canAskAgain === false ? t.settings : t.allow} onPress={permission?.canAskAgain === false ? Linking.openSettings : requestPermission} tone="green" />
        {!!permission?.accessPrivileges && permission.accessPrivileges === 'limited' && <Button title={t.edit} onPress={openLimitedPicker} />}
      </View>}

      {phase === 'deck' && current && <View style={styles.deckArea}>
        <View style={styles.statsRow}>
          <View style={styles.progressTrack}><View style={[styles.progressFill, { width: `${items.length ? (index / items.length) * 100 : 0}%` }]} /></View>
          <Text style={styles.counter}>{progress}</Text>
        </View>
        <View style={styles.infoRow}>
          <View style={styles.selectionPill}><View style={styles.selectionDot} /><Text style={styles.infoText}>{t.selected}: {deleteIds.size}</Text></View>
          <Text style={styles.sizeNotice}>{progress}</Text>
        </View>
        <View style={styles.cardStage}>
          <Animated.View {...panResponder.panHandlers} style={[styles.card, {
            transform: [{ translateX: position.x }, { translateY: position.y }, { rotate: cardRotate }],
          }]}>
            <Image source={{ uri: current.asset.uri }} style={styles.photo} contentFit="contain" transition={120} />
            <Animated.View pointerEvents="none" style={[styles.stamp, styles.keepStamp, { opacity: keepOpacity }]}><Text style={styles.keepStampText}>{t.keep}</Text></Animated.View>
            <Animated.View pointerEvents="none" style={[styles.stamp, styles.deleteStamp, { opacity: deleteOpacity }]}><Text style={styles.deleteStampText}>{t.delete}</Text></Animated.View>
            <View style={styles.datePill}><Text style={styles.dateText}>{formatDate(current.created, language)}</Text><Text style={styles.cardHint}>  ·  {index + 1} / {items.length}</Text></View>
          </Animated.View>
        </View>
        <View style={styles.actionRow}>
          <Button compact title={t.undo} onPress={undo} disabled={!decisions.length} />
          <Button title={`✕  ${t.delete}`} tone="red" onPress={() => decide('delete')} />
          <Button title={`✓  ${t.keep}`} tone="green" onPress={() => decide('keep')} />
        </View>
        <View style={styles.footerRow}>
          {permission?.accessPrivileges === 'limited' && <TouchableOpacity onPress={openLimitedPicker}><Text style={styles.linkText}>{t.edit}</Text></TouchableOpacity>}
          <Button compact title={t.finish} onPress={() => setPhase('review')} />
        </View>
      </View>}

      {phase === 'empty' && <View style={styles.center}>
        <Text style={styles.emoji}>✨</Text><Text style={styles.pageTitle}>{t.emptyTitle}</Text><Text style={styles.bodyText}>{t.emptyBody}</Text>
        <Button title={t.refresh} onPress={() => loadScreenshots()} />
      </View>}

      {phase === 'error' && <View style={styles.center}>
        <Text style={styles.pageTitle}>{t.title}</Text><Text style={styles.bodyText}>{t.deleteError}</Text>
        <Button title={t.refresh} onPress={() => loadScreenshots()} />
      </View>}

      {phase === 'review' && <View style={styles.reviewArea}>
        <Text style={styles.pageTitle}>{t.review}</Text>
        <Text style={styles.bodyText}>{t.reviewBody}</Text>
        {deleteItems.length === 0 ? <View style={styles.reviewEmpty}><Text style={styles.muted}>{t.emptyDelete}</Text></View> :
          <FlatList
            data={deleteItems}
            keyExtractor={item => item.asset.id}
            numColumns={3}
            contentContainerStyle={styles.grid}
            renderItem={({ item }) => <View style={styles.thumbCell}>
              <Image source={{ uri: item.asset.uri }} style={styles.thumb} contentFit="cover" />
              <TouchableOpacity accessibilityLabel={t.remove} onPress={() => setDeleteIds(ids => { const next = new Set(ids); next.delete(item.asset.id); return next; })} style={styles.removeBadge}>
                <Text style={styles.removeBadgeText}>−</Text>
              </TouchableOpacity>
            </View>}
          />
        }
        <View style={styles.reviewActions}>
          <Button title={t.back} onPress={() => setPhase(index >= items.length ? 'review' : 'deck')} />
          <Button title={`${t.deleteCount} (${deleteItems.length})`} tone="red" onPress={confirmDelete} disabled={!deleteItems.length || busy} />
        </View>
      </View>}

      {phase === 'summary' && <View style={styles.center}>
        <Text style={styles.emoji}>✅</Text><Text style={styles.pageTitle}>{t.summary}</Text>
        <Text style={styles.summaryCount}>{summaryCount}</Text><Text style={styles.bodyText}>{t.summaryBody}</Text>
        <Button title={t.done} tone="green" onPress={resetAfterSummary} />
      </View>}

      {busy && <View pointerEvents="none" style={styles.busyOverlay}><ActivityIndicator color="#fff" /></View>}
    </SafeAreaView>
  );
}

const styles = StyleSheet.create({
  safe: { flex: 1, backgroundColor: '#111110' },
  header: { paddingHorizontal: 24, paddingTop: 18, paddingBottom: 14, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' },
  brandBlock: { flexDirection: 'row', alignItems: 'center', gap: 12 },
  brandMark: { width: 42, height: 42, borderRadius: 21, alignItems: 'center', justifyContent: 'center', borderWidth: 1, borderColor: '#353432' },
  brandSpark: { color: '#e98769', fontSize: 25, lineHeight: 29 },
  brand: { color: '#f0eee8', fontSize: 22, fontWeight: '600', letterSpacing: -0.4 },
  subtitle: { color: '#8a8983', fontSize: 11, marginTop: 3 },
  languageButton: { paddingHorizontal: 14, paddingVertical: 10, backgroundColor: '#1a1a19', borderRadius: 22, borderWidth: 1, borderColor: '#333331' },
  languageText: { color: '#dedbd2', fontWeight: '700', fontSize: 11 },
  center: { flex: 1, alignItems: 'center', justifyContent: 'center', padding: 28, gap: 14 },
  emoji: { fontSize: 42, color: '#e98769', marginBottom: 4 },
  pageTitle: { color: '#f0eee8', fontSize: 23, fontWeight: '600', textAlign: 'center', marginTop: 12 },
  bodyText: { color: '#a09e97', textAlign: 'center', fontSize: 14, lineHeight: 21, marginVertical: 8, maxWidth: 330 },
  muted: { color: '#8a8983', fontSize: 13, textAlign: 'center', marginTop: 10 },
  button: { minHeight: 48, paddingHorizontal: 19, paddingVertical: 13, borderRadius: 24, backgroundColor: '#242423', borderWidth: 1, borderColor: '#393937', alignItems: 'center', justifyContent: 'center' },
  compactButton: { minHeight: 44, paddingHorizontal: 16 },
  greenButton: { backgroundColor: '#e98769', borderColor: '#e98769' },
  redButton: { backgroundColor: '#25211f', borderColor: '#75483c' },
  disabledButton: { opacity: 0.38 },
  buttonText: { color: '#e6e3dc', fontSize: 13, fontWeight: '600' },
  strongButtonText: { color: '#161413' },
  deckArea: { flex: 1, paddingHorizontal: 22, paddingBottom: 14 },
  statsRow: { flexDirection: 'row', alignItems: 'center', gap: 13, marginTop: 8 },
  progressTrack: { flex: 1, height: 3, borderRadius: 2, backgroundColor: '#333331', overflow: 'hidden' },
  progressFill: { height: '100%', backgroundColor: '#e98769', borderRadius: 2 },
  counter: { fontVariant: ['tabular-nums'], fontWeight: '600', color: '#e5e2da', fontSize: 12 },
  infoRow: { minHeight: 48, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' },
  selectionPill: { flexDirection: 'row', alignItems: 'center', gap: 8, backgroundColor: '#1c1c1b', paddingHorizontal: 12, paddingVertical: 8, borderRadius: 18 },
  selectionDot: { width: 7, height: 7, borderRadius: 4, backgroundColor: '#e98769' },
  infoText: { color: '#dedbd2', fontSize: 12, fontWeight: '600' },
  sizeNotice: { color: '#85847e', fontSize: 11, textAlign: 'right' },
  cardStage: { flex: 1, justifyContent: 'center', paddingVertical: 10 },
  card: { flex: 1, maxHeight: SCREEN_HEIGHT * 0.68, backgroundColor: '#1b1b1a', borderRadius: 28, overflow: 'hidden', borderWidth: 1, borderColor: '#343432' },
  photo: { flex: 1, width: '100%', backgroundColor: '#1b1b1a' },
  stamp: { position: 'absolute', top: 24, borderWidth: 2, borderRadius: 9, padding: 8, transform: [{ rotate: '-12deg' }] },
  keepStamp: { left: 18, borderColor: '#92aa91' },
  deleteStamp: { right: 18, borderColor: '#e98769', transform: [{ rotate: '12deg' }] },
  keepStampText: { fontWeight: '800', fontSize: 20, color: '#b7c9b2' },
  deleteStampText: { fontWeight: '800', fontSize: 20, color: '#e98769' },
  datePill: { position: 'absolute', bottom: 13, left: 13, flexDirection: 'row', paddingHorizontal: 12, paddingVertical: 8, borderRadius: 18, backgroundColor: 'rgba(17,17,16,0.86)' },
  dateText: { color: '#e9e6df', fontSize: 11, fontWeight: '600' },
  cardHint: { color: '#a09e97', fontSize: 11 },
  actionRow: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', gap: 8, paddingTop: 9 },
  footerRow: { minHeight: 52, flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center' },
  linkText: { color: '#e98769', fontWeight: '600', fontSize: 12 },
  reviewArea: { flex: 1, paddingHorizontal: 22, paddingTop: 16, paddingBottom: 12 },
  grid: { paddingTop: 16, paddingBottom: 12 },
  thumbCell: { flex: 1 / 3, aspectRatio: 0.72, padding: 4, position: 'relative' },
  thumb: { flex: 1, width: '100%', borderRadius: 13, backgroundColor: '#242423' },
  removeBadge: { position: 'absolute', top: 7, right: 7, width: 25, height: 25, borderRadius: 13, backgroundColor: '#e98769', alignItems: 'center', justifyContent: 'center', borderColor: '#111110', borderWidth: 1 },
  removeBadgeText: { color: '#161413', fontSize: 19, lineHeight: 21, fontWeight: '700' },
  reviewEmpty: { flex: 1, alignItems: 'center', justifyContent: 'center' },
  reviewActions: { flexDirection: 'row', justifyContent: 'space-between', gap: 10, paddingVertical: 8 },
  summaryCount: { fontSize: 56, color: '#e98769', fontWeight: '700' },
  busyOverlay: { ...StyleSheet.absoluteFillObject, backgroundColor: 'rgba(0,0,0,0.48)', justifyContent: 'center', alignItems: 'center' },
});
