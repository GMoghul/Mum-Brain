package com.gmoghul.mumbrainsorted;

// The few drawing steps the widget pictures need, in dp (MbWidgets turns them into pixels).
// MbDraw lays the widgets out with these, so the layout code is plain Java and mirrors the iPhone's
// MumBrainWidget.swift line for line.
interface MbCanvas {
    // fonts
    int SYS = 0, SYS_MED = 1, SYS_SEMI = 2, NEWS_MED_IT = 3, NEWS_REG = 4, FRAUN_IT = 5, FRAUN_SEMI = 6, FIG_MED = 7, FIG_SEMI = 8;
    // pictures
    int IMG_ICON = 0, IMG_MARK = 1;

    void rrect(float x, float y, float w, float h, float r, int argb);
    void rrectStroke(float x, float y, float w, float h, float r, float lw, int argb);
    void rrectGrad(float x, float y, float w, float h, float r, int[] colours);
    void rect(float x, float y, float w, float h, int argb);
    void circle(float cx, float cy, float r, int argb);
    void ring(float cx, float cy, float r, float lw, int argb);
    void line(float x1, float y1, float x2, float y2, float lw, int argb);
    void polyline(float[] xy, float lw, int argb);
    void polygon(float[] xy, int argb, float blur);
    void layer(float alpha);   // everything until endLayer() is faded together
    void endLayer();
    void clip(float x, float y, float w, float h, float r);
    void unclip();
    void image(int which, float x, float y, float w, float h, float r);

    float measure(String s, int font, float size);
    float ascent(int font, float size);
    float descent(int font, float size);
    void text(String s, float x, float baseline, int font, float size, int argb);
}
