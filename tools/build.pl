#!/usr/bin/perl
# Builds the website from src/ into an output folder (default: docs).
#
#   perl tools/build.pl            -> builds into docs/
#   perl tools/build.pl site       -> builds into site/
#   perl tools/build.pl --base /iselinbast   -> builds into docs/ for https://evensrii.github.io/iselinbast/
#   perl tools/build.pl --extract site       -> also adds every untranslated text to src/i18n/fr.txt (with an empty fr: line)
#
# src/pages/**.html   one file per page: a header block ("key: value" lines), a line "---", then the HTML content.
#                     The path decides the address: src/pages/kunstformer/maleri.html -> /kunstformer/maleri/
# src/i18n/fr.txt     French translations. Every page is also built in French under /fr/ (for example /fr/kunstformer/maleri/).
#                     Text without a translation is shown in Norwegian, and the build reports how many there are.
# src/assets, src/img, src/media   copied as they are.
#
# Header keys
#   title     page title (required)            menu    which top menu item is highlighted
#   layout    page | artform | exhibition      eyebrow small line above the title
#   intro     short lead paragraph             description   text for search engines (optional)
#   artform pages:     kind (label in the random gallery), sort (order in the menu), cover (image on the overview)
#   exhibition pages:  group (own | other), year, start (YYYY-MM-DD, for sorting), venue, place, dates, note, poster
use strict; use warnings; use utf8;
use File::Find; use File::Path qw(make_path remove_tree); use File::Copy qw(copy); use File::Basename qw(dirname);
use Getopt::Long;
binmode STDOUT, ':utf8';

my $ROOT = dirname(dirname(__FILE__)); $ROOT = '.' if $ROOT eq '';
my $SRC  = "$ROOT/src";
# --base /iselinbast  builds the site for a sub-folder address such as https://evensrii.github.io/iselinbast/
#                     (no CNAME, and search engines are asked not to index it)
my $BASE = ''; my $EXTRACT = 0;
GetOptions('base=s' => \$BASE, 'extract' => \$EXTRACT) or die "usage: perl tools/build.pl [--base /folder] [--extract] [outdir]\n";
$BASE =~ s{/+$}{}; $BASE = "/$BASE" if $BASE ne '' && $BASE !~ m{^/};
my $OUT  = "$ROOT/" . ($ARGV[0] // 'docs');
my $SITE = $BASE ? "https://evensrii.github.io$BASE" : 'https://iselinbast.no';

# ---------------------------------------------------------------- read pages
my @pages;
find({ no_chdir => 1, wanted => sub {
  return unless /\.html$/;
  my $file = $File::Find::name;
  open my $in, '<:utf8', $file or die "$file: $!"; local $/; my $raw = <$in>; close $in;
  $raw =~ s/\r\n/\n/g;
  my ($head, $body) = split /^---\s*$/m, $raw, 2;
  die "$file: missing '---' line\n" unless defined $body;
  my %p = (body => $body);
  for (split /\n/, $head) { $p{$1} = $2 if /^\s*(\w+)\s*:\s*(.*?)\s*$/ }
  die "$file: missing title\n" unless $p{title};
  (my $rel = $file) =~ s{^\Q$SRC\E/pages/}{}; $rel =~ s/\.html$//;
  $rel =~ s{(^|/)index$}{};
  $p{path} = $rel eq '' ? '/' : "/$rel/";
  $p{layout} //= 'page';
  push @pages, \%p;
}}, "$SRC/pages");
@pages = sort { $a->{path} cmp $b->{path} } @pages;

my @artforms = sort { ($a->{sort} // 99) <=> ($b->{sort} // 99) } grep { $_->{layout} eq 'artform' } @pages;
my @exhibitions = sort { ($b->{start} // $b->{year} // 0) cmp ($a->{start} // $a->{year} // 0) } grep { $_->{layout} eq 'exhibition' } @pages;
my @own   = grep { ($_->{group} // 'own') eq 'own' } @exhibitions;
my @other = grep { ($_->{group} // '') eq 'other' } @exhibitions;
# the poster is shown in the exhibition header, so leave it out of the gallery below
for my $p (@exhibitions) {
  $p->{body} =~ s{\s*<figure><a href="\Q$p->{poster}\E">.*?</figure>}{}s if $p->{poster};
  $p->{body} =~ s{<div class="gallery">\s*</div>\s*}{}s;
}

# ---------------------------------------------------------------- translations
# src/i18n/fr.txt holds pairs of lines:  "no: <Norwegian text>"  then  "fr: <French text>".
# "fr: =" keeps the Norwegian text (names, titles). Lines starting with # are comments.
my $LANG = 'nb';
my (%FR, @FRORDER, %MISS, @MISSORDER);
my $FRFILE = "$SRC/i18n/fr.txt";
sub norm { my $s = shift // ''; $s =~ s/\s+/ /g; $s =~ s/^ | $//g; $s }
if (-f $FRFILE) {
  open my $in, '<:utf8', $FRFILE or die; my $key;
  while (my $l = <$in>) {
    $l =~ s/\r?\n$//;
    if ($l =~ /^no:\s?(.*)$/) { $key = norm($1) }
    elsif ($l =~ /^fr:\s?(.*)$/ && defined $key) {
      my $v = $1; $v = $key if norm($v) eq '=';
      push @FRORDER, $key unless exists $FR{$key};
      $FR{$key} = $v; undef $key;
    }
  }
  close $in;
}
sub miss { my $k = shift; push @MISSORDER, $k unless $MISS{$k}++ }
# tl: translate one plain string (a header field or a label)
sub tl {
  my $s = shift; return $s if $LANG eq 'nb' || !defined $s;
  my $k = norm($s); return $s unless $k =~ /\p{L}/;
  return $FR{$k} if defined $FR{$k} && $FR{$k} ne '';
  miss($k); return $s;
}
my $BLOCK  = qr/p|li|h[1-4]|figcaption|dt|dd|blockquote|th|td|button/;
my $NESTED = qr/<(?:p|li|h[1-4]|figcaption|dt|dd|blockquote|th|td|ul|ol|dl|div|figure|section|table)\b/;
# translate a page's HTML: each innermost block (paragraph, heading, list item ...) is looked up whole;
# if it is not in the dictionary, its text pieces are looked up one by one. Loose text and alt texts as well.
sub tr_html {
  my $h = shift; return $h if $LANG eq 'nb';
  my @keep;
  $h =~ s{(<($BLOCK)\b[^>]*>)((?:(?!$NESTED).)*?)(</\2>)}{
    my ($open, $inner, $close) = ($1, $3, $4);
    push @keep, $open . tr_block($inner) . $close; "\x{E000}" . $#keep . "\x{E001}"
  }gse;
  $h = tr_pieces($h, 1);
  $h =~ s{\x{E000}(\d+)\x{E001}}{$keep[$1]}g;
  $h =~ s{\b(alt|title)="([^"]*)"}{ "$1=\"" . attr(tl(unattr($2))) . '"' }ge;
  return $h;
}
sub tr_block {
  my $in = shift; my $k = norm($in);
  return $in unless $k =~ /\p{L}/;
  return $FR{$k} if defined $FR{$k} && $FR{$k} ne '';
  my $missing = 0;
  my $out = tr_pieces($in, 0, \$missing);
  miss($k) if $missing;
  return $out;
}
# translate text between tags; $record: report missing pieces one by one
sub tr_pieces {
  my ($h, $record, $missing) = @_;
  $h =~ s{(^|>|\x{E001})([^<>\x{E000}]*)(?=<|$|\x{E000})}{
    my ($lt, $t) = ($1, $2); my $k = norm($t);
    if ($k =~ /\p{L}/ && $k !~ /^[{][{]\w+[}][}]$/) {
      if (defined $FR{$k} && $FR{$k} ne '') { (my $lead = $t) =~ s/^(\s*).*?(\s*)$/$1/s; (my $trail = $t) =~ s/^.*?(\s*)$/$1/s; $t = $lead . $FR{$k} . $trail }
      elsif ($record) { miss($k) } elsif ($missing) { $$missing = 1 }
    }
    $lt . $t
  }ge;
  return $h;
}
sub unattr { my $s = shift; $s =~ s/&quot;/"/g; $s =~ s/&lt;/</g; $s =~ s/&gt;/>/g; $s =~ s/&amp;/&/g; $s }
sub attr   { my $s = shift; $s =~ s/<[^>]*>//g; $s =~ s/&(?!\w+;|#\d+;)/&amp;/g; $s =~ s/"/&quot;/g; $s }

# ---------------------------------------------------------------- page parts
my @MENU = (
  ['Om kunstneren', '/om-kunstneren/', [
    ['Iselin Bast', '/om-kunstneren/'], ['Atelier', '/om-kunstneren/atelier/'], ['Havehuset', '/om-kunstneren/havehuset/'] ]],
  ['Kunstformer', '/kunstformer/', [ map { [$_->{title}, $_->{path}] } @artforms ]],
  ['Utstillinger', '/utstillinger/'],
  ['Iselins elever', '/elever/'],
  ['Chrix Dahl-katalog', '/chrix-dahl/'],
  ['Annet', '/annet/', [ ['Svenner fyr', '/annet/svenner-fyr/'], ['Videoer', '/annet/videoer/'] ]],
  ['CV', '/cv/'],
);

sub esc { my $s = shift // ''; $s =~ s/&(?!\w+;|#\d+;)/&amp;/g; $s =~ s/</&lt;/g; $s =~ s/>/&gt;/g; $s =~ s/"/&quot;/g; $s }
sub t   { esc(tl(shift)) }
# "Med X og Y" is shown as  Med | X og Y ; any other note as  Om | note
sub note_fact { my $n = shift // ''; return $n =~ /^Med (.+)/ ? ['Med', $1] : ['Om', $n] }
sub thumb { my $s = shift // ''; $s =~ s{/(\d+\.jpg)$}{/t/$1}; $s }
sub first_image { my $b = shift // ''; return $b =~ m{<a href="(/img/[^"]+)"} ? $1 : undef }
sub where { my $e = shift; join ', ', map { '<span>' . t($_) . '</span>' } grep { $_ } $e->{venue}, $e->{place} }

sub header_html {
  my ($active, $path) = @_; $active //= q{};
  my $nav = join '', map {
    my ($label, $href, $kids) = @$_;
    my $cls = join ' ', grep { $_ } ($kids ? 'has-sub' : ''), ($label eq $active ? 'active' : '');
    my $sub = $kids ? '<ul class="submenu">' . join('', map { "<li><a href=\"$_->[1]\">" . t($_->[0]) . '</a></li>' } @$kids) . '</ul>' : '';
    "<li class=\"$cls\"><a href=\"$href\">" . t($label) . "</a>$sub</li>";
  } @MENU;
  my ($menu, $mainnav) = (t('Meny'), t('Hovedmeny'));
  my $sub = t('Tegner · grafiker · maler');
  return <<"HTML";
<header class="topbar"><div class="wrap">
  <a class="brand" href="/"><span class="brand-name">Iselin Bast</span><span class="brand-sub">$sub</span></a>
  <button class="menu-toggle" type="button" aria-expanded="false">$menu</button>
  <nav aria-label="$mainnav"><ul class="menu">$nav</ul></nav>
  <!--LANGSWITCH-->
</div></header>
HTML
}

sub footer_html {
  my $sub = t('Tegner · grafiker · maler');
  return <<"HTML";
<footer class="footer"><div class="wrap">
  <div><a class="brand" href="/"><span class="brand-name">Iselin Bast</span><span class="brand-sub">$sub</span></a>
    <p style="margin-top:18px;max-width:26em">@{[ t('Atelier, utstillingslokale og bolig i Fuglevik utenfor Stavern.') ]}</p></div>
  <div><h4>@{[ t('Kontakt') ]}</h4><p><a href="mailto:iselinbast\@gmail.com">iselinbast\@gmail.com</a></p><p><a href="tel:+4792091509">+47 920 91 509</a></p></div>
  <div><h4>@{[ t('Snarveier') ]}</h4><p><a href="/utstillinger/">@{[ t('Utstillinger') ]}</a></p><p><a href="/kunstformer/">@{[ t('Kunstformer') ]}</a></p><p><a href="/cv/">CV</a></p><!--LANGFOOT--></div>
  <div class="small">© Iselin Bast</div>
</div></footer>
HTML
}

sub fr_path { my $p = shift; $p eq '/404.html' ? $p : "/fr$p" }

sub page_html {
  my (%a) = @_;
  my $tagline = tl('Iselin Bast – tegner, grafiker og maler');
  my $title = $a{title} eq 'Iselin Bast' ? $tagline : tl($a{title}) . ' – Iselin Bast';
  my $desc = esc(tl($a{description} // 'Iselin Bast – tegner, grafiker og maler i Fuglevik ved Stavern.'));
  my $extra = $a{scripts} // '';
  my $path = $LANG eq 'fr' ? fr_path($a{path}) : $a{path};
  my $alt = $a{path} eq '/404.html' ? '' :
    qq{<link rel="alternate" hreflang="nb" href="$SITE$a{path}">\n<link rel="alternate" hreflang="fr" href="$SITE@{[ fr_path($a{path}) ]}">\n};
  my $home = ($a{path} // '/') eq '/' ? '' : qq{<div class="wrap home-bar"><a class="btn home-btn" href="/">← @{[ t('Til forsiden') ]}</a></div>\n};
  return <<"HTML";
<!DOCTYPE html>
<html lang="@{[ $LANG eq 'fr' ? 'fr' : 'nb' ]}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>@{[esc($title)]}</title>
<meta name="description" content="$desc">
<link rel="canonical" href="$SITE$path">
$alt<meta property="og:title" content="@{[esc($title)]}">
<meta property="og:description" content="$desc">
<meta property="og:url" content="$SITE$path">
@{[ $a{image} ? qq{<meta property="og:image" content="$SITE$a{image}">\n} : '' ]}<link rel="icon" href="/assets/favicon.svg" type="image/svg+xml">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link href="https://fonts.googleapis.com/css2?family=Cormorant+Garamond:ital,wght\@0,400;0,500;1,400&amp;family=EB+Garamond:ital\@0;1&amp;family=Jost:wght\@400;500&amp;display=swap" rel="stylesheet">
<link rel="stylesheet" href="/assets/style.css">
</head>
<body class="layout-$a{layout}">
@{[ header_html($a{menu}, $a{path}) ]}
<main>
$home$a{main}
</main>
@{[ footer_html() ]}
$extra<script src="/assets/site.js" defer></script>
</body>
</html>
HTML
}

sub write_file {
  my ($path, $content) = @_;
  make_path(dirname($path));
  open my $o, '>:utf8', $path or die "$path: $!"; print $o $content; close $o;
}
sub out_for { my $p = shift; $p = fr_path($p) if $LANG eq 'fr'; return $p eq '/' ? "$OUT/index.html" : "$OUT$p" . 'index.html' }

sub poster_card {
  my $e = shift;
  my $img = $e->{poster} ? '<div class="img"><img src="' . esc(thumb($e->{poster})) . '" alt="' . t('Plakat') . ($LANG eq 'fr' ? ' : ' : ': ') . t($e->{title}) . '" loading="lazy"></div>' : '<div class="img empty"></div>';
  return "<a class=\"poster\" href=\"$e->{path}\">$img<div class=\"meta\"><span class=\"year\">$e->{year}</span><h3>" . t($e->{title}) .
         "</h3><p>" . where($e) . "<br>" . t($e->{dates}) . "</p></div></a>";
}
sub ex_item {
  my $e = shift;
  my $img = $e->{poster} ? '<img src="' . esc(thumb($e->{poster})) . '" alt="" loading="lazy">' : '<span class="noimg"></span>';
  return "<a class=\"ex-item\" href=\"$e->{path}\">$img<div><h3>" . t($e->{title}) . "</h3><p>" . where($e) . ' · ' . t($e->{dates}) . '</p>' .
         ($e->{note} ? '<p><em>' . t($e->{note}) . '</em></p>' : '') . '</div></a>';
}

# ---------------------------------------------------------------- build
remove_tree($_) for grep { -e } map { "$OUT/$_" } qw(assets img media om-kunstneren kunstformer utstillinger elever chrix-dahl cv annet fr);
make_path($OUT);

my %ART;
for my $lang ('nb', 'fr') {
  $LANG = $lang;
  for my $p (@pages) {
    my $main;
    my $body = tr_html($p->{body});
    my $eyebrow = $p->{eyebrow} ? '<p class="eyebrow">' . t($p->{eyebrow}) . '</p>' : '';
    my $intro = $p->{intro} ? '<p class="lede">' . t($p->{intro}) . '</p>' : '';
    my $h1 = t($p->{title});

    if ($p->{layout} eq 'home') {
      my $posters = join "\n", map { poster_card($_) } @own[0 .. 3];
      my $chips = join '', map { "<a href=\"$_->{path}\">" . t($_->{title}) . '</a>' } @artforms;
      ($main = $body) =~ s/\{\{recent_exhibitions\}\}/$posters/;
      $main =~ s/\{\{artform_links\}\}/$chips/g;
    }
    elsif ($p->{layout} eq 'exhibition') {
      my ($nk, $nv) = @{ note_fact($p->{note}) };
      my $facts = join '', map { $_->[1] ? '<div><dt>' . t($_->[0]) . '</dt><dd>' . $_->[1] . '</dd></div>' : '' }
        (['Sted', where($p)], ['Periode', t($p->{dates})], [$nk, $nv ? t($nv) : '']);
      my $poster = $p->{poster} ? '<figure class="ex-poster"><a href="' . esc($p->{poster}) . '"><img src="' . esc($p->{poster}) . '" alt="' . t('Plakat') . ($LANG eq 'fr' ? ' : ' : ': ') . $h1 . '"></a></figure>' : '';
      my $other = ($p->{group} // '') eq 'other';
      my $back = $other ? '/utstillinger/#andre' : '/utstillinger/';
      my $backtext = t($other ? 'Tilbake til Andre utstillinger' : 'Tilbake til Utstillinger');
      $main = <<"HTML";
<div class="wrap">
  <p class="crumbs"><a href="/utstillinger/">@{[ t('Utstillinger') ]}</a> / $p->{year}</p>
  <div class="ex-head@{[ $poster ? '' : ' no-poster' ]}">
    <div><p class="eyebrow">$p->{year} · @{[ t($p->{venue}) ]}</p><h1>$h1</h1>$intro<dl class="ex-facts">$facts</dl></div>
    $poster
  </div>
</div>
<div class="wrap content">$body</div>
<div class="wrap"><p class="back"><a class="link-arrow back-arrow" href="$back">$backtext</a></p></div>
HTML
    }
    elsif ($p->{layout} eq 'artform') {
      my $others = join '', map { "<a href=\"$_->{path}\"" . ($_ == $p ? ' class="on"' : '') . '>' . t($_->{title}) . '</a>' } @artforms;
      $main = <<"HTML";
<div class="wrap page-head"><p class="eyebrow"><a href="/kunstformer/">@{[ t('Kunstformer') ]}</a></p><h1>$h1</h1>$intro
  <div class="filter">$others</div></div>
<div class="wrap content">$body</div>
HTML
    }
    else {
      $main = <<"HTML";
<div class="wrap page-head">$eyebrow<h1>$h1</h1>$intro</div>
<div class="wrap content">$body</div>
HTML
    }
    # list placeholders available on any page
    $main =~ s/\{\{exhibitions_own\}\}/
      my %y; push @{ $y{$_->{year}} }, $_ for @own;
      join "\n", map { my $yr = $_; "<div class=\"year-group\" id=\"y$yr\"><div class=\"y\">$yr<\/div><div class=\"ex-list\">" . join('', map { ex_item($_) } @{ $y{$yr} }) . '<\/div><\/div>' } sort { $b <=> $a } keys %y
    /ge;
    $main =~ s/\{\{exhibition_years\}\}/
      my %y = map { $_->{year} => 1 } @own; join '', map { "<a href=\"#y$_\">$_<\/a>" } sort { $b <=> $a } keys %y
    /ge;
    $main =~ s/\{\{exhibitions_other\}\}/join '', map { ex_item($_) } @other/ge;
    $main =~ s/\{\{artform_cards\}\}/
      join "\n", map { my $img = $_->{cover} || first_image($_->{body}); "<a class=\"form-card\" href=\"$_->{path}\">" .
        ($img ? '<div class="img"><img src="' . thumb($img) . '" alt="" loading="lazy"><\/div>' : '') . '<h3>' . t($_->{title}) . '<\/h3><\/a>' } @artforms
    /ge;

    my $artjs = $lang eq 'fr' ? 'artworks-fr.js' : 'artworks.js';
    my $scripts = $p->{layout} eq 'home' ? qq{<script src="/assets/$artjs" defer></script>\n} : '';
    my $html = page_html(%$p, main => $main, scripts => $scripts, image => $p->{poster} // first_image($p->{body}));
    write_file(out_for($p->{path}), localize($html, $p->{path}));
  }

  # random-gallery data from the art-form pages
  my @art;
  for my $p (@artforms) {
    while ($p->{body} =~ m{<figure[^>]*>\s*<a href="(/img/[^"]+)">.*?</a>(?:<figcaption>(.*?)</figcaption>)?</figure>}sg) {
      my ($full, $cap) = ($1, $2 // '');
      next if $p->{body} =~ /data-no-random[^>]*>\s*<a href="\Q$full\E"/;
      $cap = tr_block($cap) if $LANG eq 'fr' && $cap ne '';
      my $page = $LANG eq 'fr' ? fr_path($p->{path}) : $p->{path};
      my %o = (f => $full, t => thumb($full), kind => tl($p->{kind} // $p->{title}), page => $page, title => $cap);
      push @art, '{' . join(',', map { "$_:\"" . js($o{$_}) . '"' } qw(f t kind page title)) . '}';
    }
  }
  $ART{$lang} = \@art;
}
$LANG = 'nb';

# links inside French pages lead to the French pages; the language switch leads to the other language
sub localize {
  my ($html, $path) = @_;
  my $fr = fr_path($path);
  if ($LANG eq 'fr') {
    $html =~ s{\bhref="/(?!(?:img|media|assets|fr)/|/)}{href="/fr/}g;
    $html =~ s{<!--LANGSWITCH-->}{<a class="lang-switch" href="$path" hreflang="nb" lang="nb" title="Norsk">NO</a>};
    $html =~ s{<!--LANGFOOT-->}{<p><a href="$path" hreflang="nb" lang="nb">Norsk</a></p>};
  } else {
    $html =~ s{<!--LANGSWITCH-->}{<a class="lang-switch" href="$fr" hreflang="fr" lang="fr" title="Français">FR</a>};
    $html =~ s{<!--LANGFOOT-->}{<p><a href="$fr" hreflang="fr" lang="fr">Français</a></p>};
  }
  return $html;
}
sub js { my $s = shift // ''; $s =~ s/&quot;/"/g; $s =~ s/&lt;/</g; $s =~ s/&gt;/>/g; $s =~ s/&amp;/&/g; $s =~ s/\\/\\\\/g; $s =~ s/"/\\"/g; $s }
make_path("$OUT/assets");
for my $lang ('nb', 'fr') {
  my $f = $lang eq 'fr' ? 'artworks-fr.js' : 'artworks.js';
  write_file("$OUT/assets/$f", "// Generated by tools/build.pl from the art-form pages. Do not edit.\nwindow.ARTWORKS = [\n  " . join(",\n  ", @{ $ART{$lang} }) . "\n];\n");
}

# ---------------------------------------------------------------- redirects from the old addresses
my %REDIRECT = (
  '21658444' => '/utstillinger/', '21658444/index' => '/utstillinger/',
  '21658444/441247425' => '/utstillinger/gjennom-dagens-oyne-2019/', '21658444/443187398' => '/utstillinger/til-tyra-2018/',
  '21658444/21658467' => '/utstillinger/tonsberg-2018/', '21658444/419402221' => '/utstillinger/fuglevik-2017/',
  '21658444/432375295' => '/utstillinger/juleutstilling-2016/', '21658444/419401777' => '/utstillinger/litt-naermere-2016/',
  '21658444/419401907' => '/utstillinger/litt-naermere-2016/', '21658444/21658481' => '/utstillinger/fuglevik-2015/',
  '21658444/21658480' => '/utstillinger/fuglevik-2014/', '21658444/21658476' => '/utstillinger/minneblikk-2010/',
  '21658444/21658475' => '/utstillinger/minneblikk-2010/', '21658444/21658473' => '/utstillinger/minneblikk-2010/',
  '21658444/21658469' => '/utstillinger/bilder-host-2010/', '21658444/21658469/index' => '/utstillinger/bilder-host-2010/',
  '21658444/21658469/21658469_38114771' => '/utstillinger/bilder-host-2010/',
  '21658444/21658465' => '/utstillinger/radhusgalleriet-2009/', '21658444/21658464' => '/utstillinger/blikk-2009/',
  '21658444/21658471' => '/utstillinger/nesbyen-2009/',
  '21658445' => '/kunstformer/maleri/', '21658445/index' => '/kunstformer/maleri/',
  '21658445/21658445_24826842' => '/kunstformer/maleri/', '21658445/21658445_27796802' => '/kunstformer/maleri/',
  '21658446' => '/om-kunstneren/', '21658446/index' => '/om-kunstneren/', '21658446/21658452' => '/om-kunstneren/',
  '21658446/440384008' => '/elever/', '21658447' => '/cv/', '21658448' => '/cv/',
  '21658449' => '/utstillinger/hermine-david-2004/', '21658449/index' => '/utstillinger/hermine-david-2004/',
  '21658449/21658472' => '/utstillinger/hermine-david-2004/',
  '21658450' => '/chrix-dahl/', '21658451' => '/om-kunstneren/havehuset/', '21658453' => '/annet/svenner-fyr/',
  '21658454' => '/kunstformer/litografier/', '21658455' => '/kunstformer/pastell/', '21658456' => '/kunstformer/dyptrykk/',
  '21658457' => '/kunstformer/litografier/', '21658459' => '/kunstformer/sukkerakvatint/', '21658460' => '/kunstformer/akvatint/',
  '21658461' => '/kunstformer/strektegning/',
  '21658477' => '/annet/videoer/', '21658477/index' => '/annet/videoer/',
  '21658477/21658478' => '/utstillinger/fuglevik-2015/', '21658477/21658479' => '/annet/videoer/',
  '435626173' => '/', '435626173/21658458' => '/kunstformer/maleri/',
);
for my $old (sort keys %REDIRECT) {
  my $to = $REDIRECT{$old};
  write_file("$OUT/$old.html", qq{<!DOCTYPE html>\n<html lang="nb"><head><meta charset="utf-8"><title>Flyttet</title>\n} .
    qq{<link rel="canonical" href="$SITE$to"><meta http-equiv="refresh" content="0; url=$to">\n} .
    qq{<meta name="robots" content="noindex"></head><body><p>Siden har flyttet: <a href="$to">$SITE$to</a></p></body></html>\n});
}

# ---------------------------------------------------------------- static files, sitemap, 404
sub copy_tree {
  my ($from, $to) = @_;
  return unless -d $from;
  find({ no_chdir => 1, wanted => sub {
    return unless -f;
    (my $rel = $File::Find::name) =~ s{^\Q$from\E/}{};
    make_path(dirname("$to/$rel")); copy($File::Find::name, "$to/$rel") or die "copy $rel: $!";
  }}, $from);
}
copy_tree("$SRC/assets", "$OUT/assets");
copy_tree("$SRC/img", "$OUT/img");
copy_tree("$SRC/media", "$OUT/media");
if ($BASE) { unlink "$OUT/CNAME" } else { copy("$SRC/CNAME", "$OUT/CNAME") if -f "$SRC/CNAME" }
write_file("$OUT/.nojekyll", '');
write_file("$OUT/sitemap.xml", qq{<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n} .
  join('', map { "  <url><loc>$SITE$_->{path}</loc></url>\n  <url><loc>$SITE@{[ fr_path($_->{path}) ]}</loc></url>\n" } @pages) . "</urlset>\n");
write_file("$OUT/robots.txt", "User-agent: *\nAllow: /\nSitemap: $SITE/sitemap.xml\n");
write_file("$OUT/404.html", localize(page_html(title => 'Fant ikke siden', path => '/404.html', layout => 'page', menu => '',
  main => '<div class="wrap page-head"><p class="eyebrow">404</p><h1>Fant ikke siden</h1><p class="lede">Siden finnes ikke, eller den har flyttet. Prøv menyen over, eller gå til <a href="/">forsiden</a>.</p>' .
          '<p class="lede" lang="fr">Page introuvable. Elle n’existe pas ou a été déplacée. <a href="/fr/">Accueil en français</a>.</p></div>'), '/404.html'));

# ---------------------------------------------------------------- sub-folder build: prefix every site-relative address
if ($BASE) {
  find({ no_chdir => 1, wanted => sub {
    return unless /\.(html|js|css|txt)$/;
    my $f = $File::Find::name;
    open my $i, '<:utf8', $f or die; my $c = do { local $/; <$i> }; close $i;
    my $o = $c;
    $c =~ s{\b(href|src|content|poster|data-page)="/(?!/)}{$1="$BASE/}g;
    $c =~ s{url=/(?!/)}{url=$BASE/}g;
    $c =~ s{url\(/(?!/)}{url($BASE/}g;
    $c =~ s{(\b[ftp]|page):"/(?!/)}{$1:"$BASE/}g if $f =~ /artworks(-fr)?\.js$/;
    $c =~ s{\[href\^="/img/"\]}{[href^="$BASE/img/"]}g;
    $c =~ s{<meta charset="utf-8">}{<meta charset="utf-8">\n<meta name="robots" content="noindex">} if $f =~ /\.html$/ && $c !~ /name="robots"/;
    $c =~ s{^Allow: /$}{Disallow: /}m if $f =~ /robots\.txt$/;
    if ($c ne $o) { open my $w, '>:utf8', $f or die; print $w $c; close $w }
  }}, $OUT);
}

# ---------------------------------------------------------------- report and add missing translations
if ($EXTRACT && @MISSORDER) {
  make_path(dirname($FRFILE));
  open my $o, '>>:utf8', $FRFILE or die "$FRFILE: $!";
  print $o "\n", map { "no: $_\nfr: \n\n" } grep { !exists $FR{$_} } @MISSORDER;
  close $o;
}
printf "Built %d pages in Norwegian and French (%d exhibitions, %d art forms, %d artworks in the random gallery) into %s\n",
  scalar @pages, scalar @exhibitions, scalar @artforms, scalar @{ $ART{nb} }, $OUT;
printf "French: %d texts have no translation yet and are shown in Norwegian%s\n", scalar @MISSORDER,
  ($EXTRACT ? " (added to src/i18n/fr.txt)" : '; run with --extract to list them in src/i18n/fr.txt') if @MISSORDER;
