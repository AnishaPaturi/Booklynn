import React, { useRef, useState } from "react";
import {
  ActivityIndicator,
  Modal,
  Pressable,
  ScrollView,
  Text,
  TextInput,
  View,
} from "react-native";
import * as Picker from "expo-document-picker";
import { randomUUID } from "expo-crypto";
import { api } from "../api";
import { palette } from "../model";
import { multipart } from "../library/Artwork";
import {
  blank,
  duplicate,
  edit,
  payload,
  type Book,
} from "../library/model";

type InspectResult = {
  format: string;
  fileName: string;
  fileSizeBytes: number;
  title?: string;
  author?: string;
  publisher?: string;
  publicationDate?: string;
  isbn?: string;
  language?: string;
  genre?: string;
  description?: string;
  series?: string;
  pages?: number;
  tocCount?: number;
  coverBase64?: string;
  supported: boolean;
  drmProtected: boolean;
  passwordRequired: boolean;
  fixedLayout: boolean;
  rtl: boolean;
  hasTextLayer: boolean;
  message?: string;
};

type Props = {
  visible: boolean;
  dark: boolean;
  token: string;
  books: Book[];
  targetBook?: Book;
  onClose: () => void;
  onImported: (bookId: string, openReader: boolean) => Promise<void>;
};

export function EbookImportModal({
  visible,
  dark,
  token,
  books,
  targetBook,
  onClose,
  onImported,
}: Props) {
  const c = palette(dark);
  const [asset, setAsset] = useState<Picker.DocumentPickerAsset>();
  const [inspecting, setInspecting] = useState(false);
  const [uploading, setUploading] = useState(false);
  const [progressText, setProgressText] = useState("");
  const [error, setError] = useState("");
  const [info, setInfo] = useState<InspectResult>();
  const [title, setTitle] = useState("");
  const [author, setAuthor] = useState("");
  const [bookIsbn, setBookIsbn] = useState("");
  const [publisher, setPublisher] = useState("");
  const [language, setLanguage] = useState("en");
  const [pages, setPages] = useState("");
  const [pdfPassword, setPdfPassword] = useState("");
  const [attachTarget, setAttachTarget] = useState<Book | undefined>(targetBook);
  const [separateEdition, setSeparateEdition] = useState(false);
  const abortRef = useRef<AbortController | null>(null);

  function reset() {
    abortRef.current?.abort();
    setAsset(undefined);
    setInfo(undefined);
    setError("");
    setProgressText("");
    setInspecting(false);
    setUploading(false);
    setPdfPassword("");
    setAttachTarget(targetBook);
    setSeparateEdition(false);
  }

  async function pickAndInspect(overrideAsset?: Picker.DocumentPickerAsset, pwd?: string) {
    setError("");
    let file = overrideAsset;
    if (!file) {
      const res = await Picker.getDocumentAsync({
        type: [
          "application/epub+zip",
          "application/pdf",
          "text/plain",
          "*/*",
        ],
        copyToCacheDirectory: true,
        multiple: false,
      });
      if (res.canceled || !res.assets.length) return;
      file = res.assets[0];
    }
    const ext = file.name.split(".").pop()?.toLowerCase() || "";
    if (!["epub", "pdf", "txt"].includes(ext)) {
      setAsset(file);
      setInfo(undefined);
      setError(
        `Unsupported format ".${ext}". Booklynn supports DRM-free EPUB, PDF, and TXT ebooks.`,
      );
      return;
    }
    if (!file.size || file.size <= 0) {
      setError("The selected file is empty.");
      return;
    }
    if (file.size > 512 * 1024 * 1024) {
      setError("Ebook files must be 512 MB or smaller.");
      return;
    }
    setAsset(file);
    setInspecting(true);
    setProgressText("Validating format and extracting metadata…");
    abortRef.current?.abort();
    const ctrl = new AbortController();
    abortRef.current = ctrl;
    try {
      const inspected = await api<InspectResult>(
        "/reader/inspect",
        token,
        multipart(file),
        ctrl.signal,
        false,
        undefined,
        pwd ? { "X-Document-Password": pwd } : undefined,
      );
      setInfo(inspected);
      if (!inspected.supported || inspected.drmProtected) {
        setError(inspected.message || "This ebook cannot be imported.");
      } else {
        setTitle(targetBook?.title || inspected.title || file.name.replace(/\.[^.]+$/, ""));
        setAuthor(targetBook?.author || inspected.author || "Unknown Author");
        setBookIsbn(targetBook?.isbn || inspected.isbn || "");
        setPublisher(targetBook?.publisher || inspected.publisher || "");
        setLanguage(targetBook?.language || inspected.language || "en");
        setPages(inspected.pages ? String(inspected.pages) : targetBook?.totalPages ? String(targetBook.totalPages) : "");
        if (!targetBook) {
          const matched = duplicate(books, {
            title: inspected.title || file.name.replace(/\.[^.]+$/, ""),
            author: inspected.author || "",
            isbn: inspected.isbn || "",
          });
          setAttachTarget(matched);
        }
      }
    } catch (e) {
      if (!ctrl.signal.aborted) {
        setError(e instanceof Error ? e.message : "Could not inspect ebook file.");
      }
    } finally {
      setInspecting(false);
      setProgressText("");
    }
  }

  async function confirmImport(openImmediately: boolean) {
    if (!asset || !info?.supported || info.drmProtected) return;
    setUploading(true);
    setError("");
    abortRef.current?.abort();
    const ctrl = new AbortController();
    abortRef.current = ctrl;
    let createdBookId = "";
    try {
      const target = !separateEdition ? attachTarget : undefined;
      if (target) {
        setProgressText("Attaching ebook format to existing book…");
        const existingFormats = target.details.formats
          ? target.details.formats.split("|").filter(Boolean)
          : [];
        const mergedFormats = [...new Set([...existingFormats, "Ebook"])].join("|");
        const baseDraft = {
          ...edit(target),
          formats: mergedFormats,
          totalPages: target.totalPages ? String(target.totalPages) : pages || "",
          edition: target.details.edition || "",
          publisher: target.publisher || publisher || "",
          language: target.language || language || "en",
          isbn: target.isbn || bookIsbn || "",
        };
        await api("/library", token, {
          ...payload(baseDraft),
          id: target.id,
          revision: target.revision,
          action: "save",
          operation: randomUUID(),
          favorite: target.favorite,
          separateEdition: false,
        }, ctrl.signal);
        createdBookId = target.id;
      } else {
        setProgressText("Creating personal book record…");
        const newDraft = {
          ...blank(),
          title: title.trim() || info.title || asset.name.replace(/\.[^.]+$/, ""),
          author: author.trim() || "Unknown Author",
          formats: "Ebook",
          readingStatus: "CURRENTLY_READING",
          isbn: bookIsbn.trim(),
          publisher: publisher.trim(),
          language: language.trim() || "en",
          totalPages: pages.trim(),
          genre: info.genre || "",
          series: info.series || "",
          description: info.description || "",
        };
        const saved = await api<{ id: string }>(
          "/library",
          token,
          {
            ...payload(newDraft),
            revision: 0,
            action: "save",
            operation: randomUUID(),
            favorite: false,
            separateEdition,
          },
          ctrl.signal,
        );
        createdBookId = saved.id;
      }

      setProgressText(`Uploading ${asset.name} (${Math.max(1, Math.round((asset.size || 0) / 1024))} KB)…`);
      await api(`/books/${createdBookId}/files`, token, multipart(asset), ctrl.signal);
      setProgressText("Import complete!");
      reset();
      await onImported(createdBookId, openImmediately);
    } catch (e) {
      if (ctrl.signal.aborted) {
        setError("Import cancelled.");
      } else {
        setError(
          (createdBookId
            ? "Book record created, but file upload failed (you can retry safely): "
            : "Import failed: ") + (e instanceof Error ? e.message : "Unknown error"),
        );
      }
    } finally {
      setUploading(false);
      setProgressText("");
    }
  }

  const matchedDuplicate =
    !targetBook && info?.supported
      ? duplicate(books, {
          title: title || info.title || "",
          author: author || info.author || "",
          isbn: bookIsbn || info.isbn || "",
        })
      : undefined;

  return (
    <Modal visible={visible} transparent animationType="fade" onRequestClose={() => { reset(); onClose(); }}>
      <View
        style={{
          flex: 1,
          backgroundColor: "#00000088",
          justifyContent: "center",
          padding: 16,
        }}
      >
        <View
          style={{
            backgroundColor: c.paper,
            borderRadius: 14,
            borderWidth: 1,
            borderColor: c.line,
            maxHeight: "90%",
            maxWidth: 580,
            width: "100%",
            alignSelf: "center",
            padding: 18,
            gap: 12,
          }}
        >
          <View style={{ flexDirection: "row", justifyContent: "space-between", alignItems: "center" }}>
            <Text style={{ fontFamily: "Title", fontSize: 24, color: c.ink }}>
              {targetBook ? `Attach Ebook to ${targetBook.title}` : "Import Ebook"}
            </Text>
            <Pressable
              accessibilityRole="button"
              onPress={() => {
                reset();
                onClose();
              }}
              style={{ padding: 8 }}
            >
              <Text style={{ fontFamily: "Mono", fontSize: 16, color: c.meta }}>✕</Text>
            </Pressable>
          </View>

          <ScrollView contentContainerStyle={{ gap: 12 }}>
            <Text style={{ fontFamily: "Body", fontSize: 14, color: c.body, lineHeight: 20 }}>
              Supports DRM-free EPUB (reflowable & fixed-layout), PDF (including password-protected), and TXT. Files are stored privately under your Booklynn account.
            </Text>

            <View style={{ flexDirection: "row", gap: 8, flexWrap: "wrap" }}>
              <Pressable
                accessibilityRole="button"
                disabled={inspecting || uploading}
                onPress={() => void pickAndInspect()}
                style={{
                  backgroundColor: c.accent,
                  paddingHorizontal: 14,
                  paddingVertical: 11,
                  borderRadius: 9,
                  opacity: inspecting || uploading ? 0.6 : 1,
                }}
              >
                <Text style={{ color: "#fffaf1", fontFamily: "Body", fontSize: 14 }}>
                  {asset ? "Choose Different File" : "Select Ebook File"}
                </Text>
              </Pressable>
              {(inspecting || uploading) && (
                <Pressable
                  accessibilityRole="button"
                  onPress={() => abortRef.current?.abort()}
                  style={{
                    backgroundColor: c.well,
                    borderWidth: 1,
                    borderColor: c.line,
                    paddingHorizontal: 14,
                    paddingVertical: 11,
                    borderRadius: 9,
                  }}
                >
                  <Text style={{ color: c.body, fontFamily: "Body", fontSize: 14 }}>Cancel</Text>
                </Pressable>
              )}
            </View>

            {(inspecting || uploading) && (
              <View style={{ flexDirection: "row", alignItems: "center", gap: 10, padding: 10, backgroundColor: c.well, borderRadius: 8 }}>
                <ActivityIndicator color={c.brass} />
                <Text style={{ color: c.body, fontFamily: "Body", fontSize: 13 }}>{progressText}</Text>
              </View>
            )}

            {!!error && (
              <View style={{ padding: 12, backgroundColor: "#7A2E2418", borderRadius: 8, borderWidth: 1, borderColor: c.accent, gap: 8 }}>
                <Text style={{ color: c.accent, fontFamily: "Body", fontSize: 13 }}>{error}</Text>
                {asset && (
                  <Pressable
                    accessibilityRole="button"
                    onPress={() => void pickAndInspect(asset, pdfPassword)}
                    style={{ alignSelf: "flex-start", paddingHorizontal: 10, paddingVertical: 6, backgroundColor: c.paper, borderRadius: 6, borderWidth: 1, borderColor: c.line }}
                  >
                    <Text style={{ color: c.ink, fontSize: 13 }}>Retry</Text>
                  </Pressable>
                )}
              </View>
            )}

            {info?.passwordRequired && (
              <View style={{ padding: 12, backgroundColor: c.well, borderRadius: 8, borderWidth: 1, borderColor: c.brass, gap: 8 }}>
                <Text style={{ fontFamily: "Body", fontSize: 13, color: c.ink }}>
                  This PDF is password-protected. Enter the password to inspect metadata (optional — you can also unlock it in the reader):
                </Text>
                <View style={{ flexDirection: "row", gap: 8 }}>
                  <TextInput
                    secureTextEntry
                    value={pdfPassword}
                    onChangeText={setPdfPassword}
                    placeholder="PDF password"
                    placeholderTextColor={c.meta}
                    style={{
                      flex: 1,
                      backgroundColor: c.paper,
                      borderColor: c.line,
                      borderWidth: 1,
                      borderRadius: 8,
                      padding: 10,
                      color: c.ink,
                    }}
                  />
                  <Pressable
                    accessibilityRole="button"
                    onPress={() => asset && void pickAndInspect(asset, pdfPassword)}
                    style={{ backgroundColor: c.brass, paddingHorizontal: 14, justifyContent: "center", borderRadius: 8 }}
                  >
                    <Text style={{ color: "#241812", fontWeight: "600" }}>Unlock</Text>
                  </Pressable>
                </View>
              </View>
            )}

            {info && info.supported && !info.drmProtected && (
              <View style={{ gap: 10, padding: 12, backgroundColor: c.well, borderRadius: 10, borderWidth: 1, borderColor: c.line }}>
                <Text style={{ fontFamily: "Mono", fontSize: 12, color: c.meta }}>
                  {info.format} · {Math.max(1, Math.round(info.fileSizeBytes / 1024))} KB
                  {info.tocCount ? ` · ${info.tocCount} TOC entries` : ""}
                  {info.fixedLayout ? " · Fixed-layout" : ""}
                  {info.rtl ? " · RTL" : ""}
                  {!info.hasTextLayer && info.format === "PDF" ? " · Scanned / image-only" : ""}
                </Text>
                {!!info.message && (
                  <Text style={{ fontFamily: "Body", fontSize: 13, color: c.green }}>{info.message}</Text>
                )}

                {matchedDuplicate && !targetBook && (
                  <View style={{ padding: 10, backgroundColor: c.paper, borderRadius: 8, borderWidth: 1, borderColor: c.brass, gap: 6 }}>
                    <Text style={{ fontFamily: "Title", fontSize: 17, color: c.ink }}>
                      Matching Book Found in Library
                    </Text>
                    <Text style={{ fontFamily: "Body", fontSize: 13, color: c.body }}>
                      “{matchedDuplicate.title}” by {matchedDuplicate.author} ({matchedDuplicate.details.formats}). Attach this ebook as an additional reading format instead of creating a duplicate?
                    </Text>
                    <View style={{ flexDirection: "row", gap: 8, flexWrap: "wrap" }}>
                      <Pressable
                        onPress={() => {
                          setAttachTarget(matchedDuplicate);
                          setSeparateEdition(false);
                        }}
                        style={{
                          paddingHorizontal: 10,
                          paddingVertical: 7,
                          borderRadius: 7,
                          backgroundColor: !separateEdition ? c.accent : c.well,
                        }}
                      >
                        <Text style={{ color: !separateEdition ? "#fff" : c.ink, fontSize: 13 }}>
                          Attach as Ebook Format
                        </Text>
                      </Pressable>
                      <Pressable
                        onPress={() => {
                          setSeparateEdition(true);
                          setAttachTarget(undefined);
                        }}
                        style={{
                          paddingHorizontal: 10,
                          paddingVertical: 7,
                          borderRadius: 7,
                          backgroundColor: separateEdition ? c.accent : c.well,
                        }}
                      >
                        <Text style={{ color: separateEdition ? "#fff" : c.ink, fontSize: 13 }}>
                          Import as Separate Edition
                        </Text>
                      </Pressable>
                    </View>
                  </View>
                )}

                {!attachTarget && (
                  <>
                    <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>TITLE</Text>
                    <TextInput
                      value={title}
                      onChangeText={setTitle}
                      style={{ backgroundColor: c.paper, borderColor: c.line, borderWidth: 1, borderRadius: 7, padding: 10, color: c.ink }}
                    />
                    <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>AUTHOR</Text>
                    <TextInput
                      value={author}
                      onChangeText={setAuthor}
                      style={{ backgroundColor: c.paper, borderColor: c.line, borderWidth: 1, borderRadius: 7, padding: 10, color: c.ink }}
                    />
                    <View style={{ flexDirection: "row", gap: 8 }}>
                      <View style={{ flex: 1 }}>
                        <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>ISBN</Text>
                        <TextInput
                          value={bookIsbn}
                          onChangeText={setBookIsbn}
                          style={{ backgroundColor: c.paper, borderColor: c.line, borderWidth: 1, borderRadius: 7, padding: 10, color: c.ink }}
                        />
                      </View>
                      <View style={{ width: 95 }}>
                        <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>PAGES</Text>
                        <TextInput
                          value={pages}
                          onChangeText={setPages}
                          keyboardType="numeric"
                          style={{ backgroundColor: c.paper, borderColor: c.line, borderWidth: 1, borderRadius: 7, padding: 10, color: c.ink }}
                        />
                      </View>
                    </View>
                    <View style={{ flexDirection: "row", gap: 8 }}>
                      <View style={{ flex: 1 }}>
                        <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>PUBLISHER</Text>
                        <TextInput
                          value={publisher}
                          onChangeText={setPublisher}
                          style={{ backgroundColor: c.paper, borderColor: c.line, borderWidth: 1, borderRadius: 7, padding: 10, color: c.ink }}
                        />
                      </View>
                      <View style={{ width: 95 }}>
                        <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>LANG</Text>
                        <TextInput
                          value={language}
                          onChangeText={setLanguage}
                          style={{ backgroundColor: c.paper, borderColor: c.line, borderWidth: 1, borderRadius: 7, padding: 10, color: c.ink }}
                        />
                      </View>
                    </View>
                  </>
                )}

                <View style={{ flexDirection: "row", gap: 8, flexWrap: "wrap", marginTop: 4 }}>
                  <Pressable
                    accessibilityRole="button"
                    disabled={uploading}
                    onPress={() => void confirmImport(true)}
                    style={{ backgroundColor: c.accent, paddingHorizontal: 14, paddingVertical: 11, borderRadius: 9 }}
                  >
                    <Text style={{ color: "#fffaf1", fontWeight: "600", fontSize: 14 }}>
                      Confirm & Open Reader
                    </Text>
                  </Pressable>
                  <Pressable
                    accessibilityRole="button"
                    disabled={uploading}
                    onPress={() => void confirmImport(false)}
                    style={{ backgroundColor: c.paper, borderWidth: 1, borderColor: c.line, paddingHorizontal: 14, paddingVertical: 11, borderRadius: 9 }}
                  >
                    <Text style={{ color: c.ink, fontSize: 14 }}>Import to Library</Text>
                  </Pressable>
                </View>
              </View>
            )}
          </ScrollView>
        </View>
      </View>
    </Modal>
  );
}
