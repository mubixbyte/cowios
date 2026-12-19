/*
 * CowiOS "Moof!" easter egg. Hidden app (SBAppTags hidden, no Home Screen icon); Settings opens it with
 * cowmoof:// after 7 taps on "Версия порта" (About > iOS Version).
 *
 * Black screen, our pixel logo (queen checkmating Android) in the middle, pixel Apple logos drifting over
 * the whole screen. Hold the logo: it grows and the haptics ramp from light to heavy; at full charge it
 * bursts and the mini-game starts: 30 s, tap the flying Apple logos (+1), don't tap the Androids (-3).
 * Colours: the icon's greens, white and black only.
 */
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>

#define C_WHITE  [UIColor colorWithRed:236/255.0 green:236/255.0 blue:236/255.0 alpha:1]
#define C_GREEN  [UIColor colorWithRed:61/255.0 green:220/255.0 blue:132/255.0 alpha:1]
#define C_DGREEN [UIColor colorWithRed:24/255.0 green:96/255.0 blue:58/255.0 alpha:1]

static const CGFloat CHARGE_TIME = 2.2;
static const CGFloat GAME_TIME = 30;

/* ---------- pixel art ---------- */

static NSArray<NSString *> *APPLE_PX, *ANDROID_PX;

static UIImage *
pixmap(NSArray<NSString *> *rows, NSDictionary<NSString *, UIColor *> *pal, CGFloat s)
{
	CGSize sz = CGSizeMake(rows[0].length * s, rows.count * s);
	UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat preferredFormat];
	f.opaque = NO;
	return [[[UIGraphicsImageRenderer alloc] initWithSize:sz format:f] imageWithActions:^(UIGraphicsImageRendererContext *c) {
		for (NSUInteger y = 0; y < rows.count; y++) {
			for (NSUInteger x = 0; x < rows[y].length; x++) {
				UIColor *col = pal[[rows[y] substringWithRange:NSMakeRange(x, 1)]];
				if (col) {
					[col setFill];
					UIRectFill(CGRectMake(x * s, y * s, s, s));
				}
			}
		}
	}];
}

static NSDictionary<NSString *, NSArray<NSString *> *> *
glyphs(void)
{
	static NSDictionary *g;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		g = @{
		@"0": @[@".XXX.", @"X...X", @"X..XX", @"X.X.X", @"XX..X", @"X...X", @".XXX."],
		@"1": @[@"..X..", @".XX..", @"..X..", @"..X..", @"..X..", @"..X..", @".XXX."],
		@"2": @[@".XXX.", @"X...X", @"....X", @"...X.", @"..X..", @".X...", @"XXXXX"],
		@"3": @[@"XXXX.", @"....X", @"....X", @".XXX.", @"....X", @"....X", @"XXXX."],
		@"4": @[@"...X.", @"..XX.", @".X.X.", @"X..X.", @"XXXXX", @"...X.", @"...X."],
		@"5": @[@"XXXXX", @"X....", @"XXXX.", @"....X", @"....X", @"X...X", @".XXX."],
		@"6": @[@"..XX.", @".X...", @"X....", @"XXXX.", @"X...X", @"X...X", @".XXX."],
		@"7": @[@"XXXXX", @"....X", @"...X.", @"..X..", @".X...", @".X...", @".X..."],
		@"8": @[@".XXX.", @"X...X", @"X...X", @".XXX.", @"X...X", @"X...X", @".XXX."],
		@"9": @[@".XXX.", @"X...X", @"X...X", @".XXXX", @"....X", @"...X.", @".XX.."],
		@"M": @[@"X...X", @"XX.XX", @"X.X.X", @"X.X.X", @"X...X", @"X...X", @"X...X"],
		@"o": @[@".....", @".....", @".XXX.", @"X...X", @"X...X", @"X...X", @".XXX."],
		@"f": @[@"..XX", @".X..", @"XXXX", @".X..", @".X..", @".X..", @".X.."],
		@"!": @[@"X", @"X", @"X", @"X", @"X", @".", @"X"],
		@"Р": @[@"XXXX.", @"X...X", @"X...X", @"XXXX.", @"X....", @"X....", @"X...."],
		@"Е": @[@"XXXXX", @"X....", @"X....", @"XXXX.", @"X....", @"X....", @"XXXXX"],
		@"К": @[@"X...X", @"X..X.", @"X.X..", @"XX...", @"X.X..", @"X..X.", @"X...X"],
		@"О": @[@".XXX.", @"X...X", @"X...X", @"X...X", @"X...X", @"X...X", @".XXX."],
		@"Д": @[@"..XX.", @".X.X.", @".X.X.", @".X.X.", @".X.X.", @"XXXXX", @"X...X"],
		@"З": @[@".XXX.", @"X...X", @"....X", @"..XX.", @"....X", @"X...X", @".XXX."],
		@"А": @[@".XXX.", @"X...X", @"X...X", @"XXXXX", @"X...X", @"X...X", @"X...X"],
		@"Ж": @[@"X.X.X", @"X.X.X", @".XXX.", @"..X..", @".XXX.", @"X.X.X", @"X.X.X"],
		@"М": @[@"X...X", @"XX.XX", @"X.X.X", @"X.X.X", @"X...X", @"X...X", @"X...X"],
		@"И": @[@"X...X", @"X...X", @"X..XX", @"X.X.X", @"XX..X", @"X...X", @"X...X"],
		@"Т": @[@"XXXXX", @"..X..", @"..X..", @"..X..", @"..X..", @"..X..", @"..X.."],
		@"+": @[@".....", @"..X..", @"..X..", @"XXXXX", @"..X..", @"..X..", @"....."],
		@"-": @[@".....", @".....", @".....", @"XXXXX", @".....", @".....", @"....."],
		@" ": @[@"...", @"...", @"...", @"...", @"...", @"...", @"..."],
		};
	});
	return g;
}

/* White pixel text with a one-pixel green shadow (like the boot screen). */
static UIImage *
pixtext(NSString *s, CGFloat px, UIColor *fg, UIColor *sh)
{
	NSDictionary *g = glyphs();
	NSMutableArray *gs = [NSMutableArray array];
	CGFloat w = 1;
	for (NSUInteger i = 0; i < s.length; i++) {
		NSArray *gl = g[[s substringWithRange:NSMakeRange(i, 1)]] ?: g[@" "];
		[gs addObject:gl];
		w += [gl[0] length] + 1;
	}
	CGSize sz = CGSizeMake(w * px, 8 * px);
	UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat preferredFormat];
	f.opaque = NO;
	return [[[UIGraphicsImageRenderer alloc] initWithSize:sz format:f] imageWithActions:^(UIGraphicsImageRendererContext *c) {
		for (int pass = 0; pass < 2; pass++) {
			[(pass ? fg : sh) setFill];
			CGFloat x = 0;
			for (NSArray<NSString *> *gl in gs) {
				for (NSUInteger y = 0; y < gl.count; y++) {
					for (NSUInteger i = 0; i < gl[y].length; i++) {
						if ([gl[y] characterAtIndex:i] == 'X') {
							UIRectFill(CGRectMake((x + i + (pass ? 0 : 1)) * px, (y + (pass ? 0 : 1)) * px, px, px));
						}
					}
				}
				x += [gl[0] length] + 1;
			}
		}
	}];
}

/* ---------- sprites ---------- */

@interface Sprite : NSObject
@property (nonatomic, strong) CALayer *layer;
@property (nonatomic) CGPoint p, v, boost;
@property (nonatomic) CGFloat ang, spin, age;
@property (nonatomic) BOOL android, dead;
@end
@implementation Sprite
@end

static CGFloat
rnd(CGFloat a, CGFloat b)
{
	return a + (b - a) * (arc4random_uniform(1u << 24) / (CGFloat)(1u << 24));
}

/* ---------- view controller ---------- */

typedef enum { ST_IDLE, ST_CHARGE, ST_BURST, ST_GAME, ST_OVER } State;

@interface MoofVC : UIViewController
@end

@implementation MoofVC {
	CADisplayLink *link;
	CFTimeInterval last;
	State st;
	NSMutableArray<Sprite *> *drift, *targets;
	NSArray<UIImage *> *appleImgs;
	UIImage *androidImg;
	UIImageView *logo, *scoreBig, *hudScore, *hudTime;
	UIView *flash;
	CGFloat charge, nextBuzz, gameLeft, spawnIn;
	int score;
	UIImpactFeedbackGenerator *hLight, *hMed, *hHeavy, *hRigid;
	UINotificationFeedbackGenerator *hNote;
}

- (UIImageView *)pixView:(UIImage *)img
{
	UIImageView *v = [[UIImageView alloc] initWithImage:img];
	v.layer.magnificationFilter = kCAFilterNearest;
	v.layer.minificationFilter = kCAFilterNearest;
	v.contentMode = UIViewContentModeScaleAspectFit;
	[self.view addSubview:v];
	return v;
}

- (void)viewDidLoad
{
	[super viewDidLoad];
	self.view.backgroundColor = UIColor.blackColor;
	self.view.multipleTouchEnabled = YES;

	appleImgs = @[
		pixmap(APPLE_PX, @{@"X": C_WHITE, @"L": C_GREEN}, 4),
		pixmap(APPLE_PX, @{@"X": C_GREEN, @"L": C_WHITE}, 4),
		pixmap(APPLE_PX, @{@"X": C_DGREEN, @"L": C_GREEN}, 4),
	];
	androidImg = pixmap(ANDROID_PX, @{@"X": C_GREEN, @"K": UIColor.blackColor}, 4);

	drift = [NSMutableArray array];
	targets = [NSMutableArray array];

	logo = [self pixView:[UIImage imageWithContentsOfFile:[[NSBundle mainBundle] pathForResource:@"logo" ofType:@"png"]]];
	logo.userInteractionEnabled = YES;
	UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(hold:)];
	lp.minimumPressDuration = 0.08;
	[logo addGestureRecognizer:lp];

	scoreBig = [self pixView:nil];
	hudScore = [self pixView:nil];
	hudTime = [self pixView:nil];

	flash = [[UIView alloc] init];
	flash.backgroundColor = C_WHITE;
	flash.alpha = 0;
	flash.userInteractionEnabled = NO;
	[self.view addSubview:flash];

	hLight = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
	hMed = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
	hHeavy = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleHeavy];
	hRigid = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleRigid];
	hNote = [UINotificationFeedbackGenerator new];

	[self setState:ST_IDLE];
}

- (void)viewDidLayoutSubviews
{
	[super viewDidLayoutSubviews];
	CGRect b = self.view.bounds;
	UIEdgeInsets safe = self.view.safeAreaInsets;
	flash.frame = b;
	if (drift.count == 0 && b.size.width > 0) {
		for (int i = 0; i < 34; i++) {
			Sprite *s = [Sprite new];
			s.layer = [CALayer layer];
			s.layer.contents = (id)appleImgs[i % 3].CGImage;
			s.layer.magnificationFilter = kCAFilterNearest;
			CGFloat side = rnd(16, 46);
			s.layer.bounds = CGRectMake(0, 0, side, side * 13 / 11);
			s.layer.opacity = rnd(0.25, 0.8);
			s.p = CGPointMake(rnd(0, b.size.width), rnd(0, b.size.height));
			CGFloat a = rnd(0, 2 * M_PI), sp = rnd(10, 38);
			s.v = CGPointMake(cos(a) * sp, sin(a) * sp);
			s.ang = rnd(-0.4, 0.4);
			s.spin = rnd(-0.35, 0.35);
			[self.view.layer insertSublayer:s.layer atIndex:0];
			[drift addObject:s];
		}
	}
	CGFloat lw = b.size.width * 0.5, lh = lw * 24 / 26;
	CGPoint c = CGPointMake(CGRectGetMidX(b), CGRectGetMidY(b));
	logo.bounds = CGRectMake(0, 0, lw, lh);
	logo.center = c;
	if (scoreBig.image) {
		CGFloat sh = 70, sw = sh * scoreBig.image.size.width / scoreBig.image.size.height;
		scoreBig.frame = CGRectMake(c.x - sw / 2, c.y - lh / 2 - 40 - sh, sw, sh);
	}
	[self layoutHud:safe];
}

- (void)layoutHud:(UIEdgeInsets)safe
{
	CGRect b = self.view.bounds;
	CGFloat h = 34, top = MAX(safe.top, 20) + 8;
	if (hudScore.image) {
		hudScore.frame = CGRectMake(22, top, h * hudScore.image.size.width / hudScore.image.size.height, h);
	}
	if (hudTime.image) {
		CGFloat w = h * hudTime.image.size.width / hudTime.image.size.height;
		hudTime.frame = CGRectMake(b.size.width - 22 - w, top, w, h);
	}
}

- (void)viewDidAppear:(BOOL)animated
{
	[super viewDidAppear:animated];
	if (!link) {
		link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick:)];
		[link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
	}
	[hLight prepare];
}

- (void)setState:(State)s
{
	st = s;
	scoreBig.hidden = (s != ST_OVER && s != ST_CHARGE) || !scoreBig.image;
	hudScore.hidden = hudTime.hidden = (s != ST_GAME);
	for (Sprite *d in drift) {
		d.layer.hidden = NO;
	}
}

/* ---------- hold to charge ---------- */

- (void)hold:(UILongPressGestureRecognizer *)g
{
	if (g.state == UIGestureRecognizerStateBegan && (st == ST_IDLE || st == ST_OVER)) {
		charge = 0;
		nextBuzz = 0;
		[hLight prepare];
		[hMed prepare];
		[hHeavy prepare];
		[self setState:ST_CHARGE];
	} else if ((g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled ||
	    g.state == UIGestureRecognizerStateFailed) && st == ST_CHARGE) {
		[self setState:scoreBig.image ? ST_OVER : ST_IDLE];
		[UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.45 initialSpringVelocity:0
		    options:UIViewAnimationOptionBeginFromCurrentState animations:^{ self->logo.transform = CGAffineTransformIdentity; }
		    completion:nil];
		charge = 0;
	}
}

- (void)buzz
{
	CGFloat t = charge;
	UIImpactFeedbackGenerator *g = t < 0.33 ? hLight : (t < 0.66 ? hMed : hHeavy);
	[g impactOccurredWithIntensity:0.3 + 0.7 * t];
	[g prepare];
	nextBuzz = 0.2 - 0.16 * t;
}

- (void)burst
{
	[self setState:ST_BURST];
	[hHeavy impactOccurredWithIntensity:1];
	[hNote notificationOccurred:UINotificationFeedbackTypeSuccess];
	CGPoint c = logo.center;
	for (Sprite *d in drift) {
		CGFloat dx = d.p.x - c.x, dy = d.p.y - c.y, l = MAX(hypot(dx, dy), 1);
		d.boost = CGPointMake(dx / l * rnd(500, 1100), dy / l * rnd(500, 1100));
	}
	flash.alpha = 0.85;
	[UIView animateWithDuration:0.5 animations:^{ self->flash.alpha = 0; }];
	[UIView animateWithDuration:0.35 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
		self->logo.transform = CGAffineTransformMakeScale(3.2, 3.2);
		self->logo.alpha = 0;
	} completion:^(BOOL f) {
		self->logo.hidden = YES;
		self->logo.transform = CGAffineTransformIdentity;
		self->logo.alpha = 1;
		[self startGame];
	}];
}

/* ---------- mini-game ---------- */

- (void)setHud
{
	hudScore.image = pixtext([NSString stringWithFormat:@"%d", score], 1, C_WHITE, C_GREEN);
	hudTime.image = pixtext([NSString stringWithFormat:@"%d", (int)ceil(MAX(gameLeft, 0))], 1, C_WHITE, C_DGREEN);
	[self layoutHud:self.view.safeAreaInsets];
}

- (void)startGame
{
	score = 0;
	gameLeft = GAME_TIME;
	spawnIn = 0.3;
	[self setHud];
	[self setState:ST_GAME];
	for (Sprite *d in drift) {
		d.layer.opacity = MIN(d.layer.opacity, 0.3);
	}
}

- (void)spawn
{
	CGRect b = self.view.bounds;
	CGFloat prog = 1 - gameLeft / GAME_TIME;
	Sprite *s = [Sprite new];
	s.android = rnd(0, 1) < 0.18 + 0.12 * prog;
	s.layer = [CALayer layer];
	s.layer.contents = (id)(s.android ? androidImg : appleImgs[arc4random_uniform(2)]).CGImage;
	s.layer.magnificationFilter = kCAFilterNearest;
	CGFloat side = s.android ? 58 : 54;
	UIImage *im = s.android ? androidImg : appleImgs[0];
	s.layer.bounds = CGRectMake(0, 0, side, side * im.size.height / im.size.width);
	s.layer.zPosition = 10;
	CGFloat m = 50;
	CGPoint from, to;
	switch (arc4random_uniform(4)) {
	case 0: from = CGPointMake(rnd(0, b.size.width), -m); to = CGPointMake(rnd(0, b.size.width), b.size.height + m); break;
	case 1: from = CGPointMake(rnd(0, b.size.width), b.size.height + m); to = CGPointMake(rnd(0, b.size.width), -m); break;
	case 2: from = CGPointMake(-m, rnd(80, b.size.height - 80)); to = CGPointMake(b.size.width + m, rnd(80, b.size.height - 80)); break;
	default: from = CGPointMake(b.size.width + m, rnd(80, b.size.height - 80)); to = CGPointMake(-m, rnd(80, b.size.height - 80)); break;
	}
	CGFloat sp = rnd(140, 220) + 160 * prog, dx = to.x - from.x, dy = to.y - from.y, l = hypot(dx, dy);
	s.p = from;
	s.v = CGPointMake(dx / l * sp, dy / l * sp);
	s.spin = rnd(-1.5, 1.5);
	[self.view.layer addSublayer:s.layer];
	[targets addObject:s];
}

- (void)pop:(Sprite *)s
{
	s.dead = YES;
	CALayer *L = s.layer;
	[CATransaction begin];
	[CATransaction setCompletionBlock:^{ [L removeFromSuperlayer]; }];
	CABasicAnimation *sc = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
	sc.fromValue = @1;
	sc.toValue = @1.9;
	CABasicAnimation *op = [CABasicAnimation animationWithKeyPath:@"opacity"];
	op.fromValue = @1;
	op.toValue = @0;
	CAAnimationGroup *g = [CAAnimationGroup animation];
	g.animations = @[sc, op];
	g.duration = 0.22;
	g.fillMode = kCAFillModeForwards;
	g.removedOnCompletion = NO;
	[L addAnimation:g forKey:@"pop"];
	[CATransaction commit];

	UIImageView *f = [self pixView:pixtext(s.android ? @"-3" : @"+1", 1, s.android ? C_GREEN : C_WHITE,
	    s.android ? C_DGREEN : C_GREEN)];
	f.frame = CGRectMake(s.p.x - 20, s.p.y - 34, 40, 40 * f.image.size.height / f.image.size.width);
	[UIView animateWithDuration:0.6 animations:^{
		f.center = CGPointMake(f.center.x, f.center.y - 50);
		f.alpha = 0;
	} completion:^(BOOL d) { [f removeFromSuperview]; }];
}

- (void)shake
{
	CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.x"];
	a.values = @[@0, @-14, @12, @-8, @5, @0];
	a.duration = 0.35;
	[self.view.layer addAnimation:a forKey:@"shake"];
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event
{
	if (st != ST_GAME) {
		return;
	}
	for (UITouch *t in touches) {
		CGPoint q = [t locationInView:self.view];
		Sprite *hit = nil;
		CGFloat bestd = 1e9;
		for (Sprite *s in targets) {
			CGFloat d = hypot(s.p.x - q.x, s.p.y - q.y);
			if (!s.dead && d < s.layer.bounds.size.width * 0.85 && d < bestd) {
				hit = s;
				bestd = d;
			}
		}
		if (!hit) {
			continue;
		}
		if (hit.android) {
			score = MAX(0, score - 3);
			[hNote notificationOccurred:UINotificationFeedbackTypeError];
			[self shake];
		} else {
			score++;
			[hRigid impactOccurredWithIntensity:0.6];
			[hRigid prepare];
		}
		[self pop:hit];
		[self setHud];
	}
}

- (void)endGame
{
	for (Sprite *s in targets) {
		[s.layer removeFromSuperlayer];
	}
	[targets removeAllObjects];
	NSUserDefaults *u = NSUserDefaults.standardUserDefaults;
	BOOL newRec = score > [u integerForKey:@"best"];
	if (newRec) {
		[u setInteger:score forKey:@"best"];   /* shown in Settings > About > iOS Version */
		[u synchronize];
	}
	scoreBig.image = pixtext([NSString stringWithFormat:@"%d", score], 1, newRec ? C_GREEN : C_WHITE, newRec ? C_DGREEN : C_GREEN);
	[hNote notificationOccurred:UINotificationFeedbackTypeSuccess];
	for (Sprite *d in drift) {
		d.layer.opacity = rnd(0.25, 0.8);
	}
	logo.hidden = NO;
	logo.transform = CGAffineTransformMakeScale(0.05, 0.05);
	[self setState:ST_OVER];
	[self.view setNeedsLayout];
	[UIView animateWithDuration:0.6 delay:0 usingSpringWithDamping:0.5 initialSpringVelocity:0 options:0
	    animations:^{ self->logo.transform = CGAffineTransformIdentity; } completion:nil];
}

/* ---------- frame loop ---------- */

- (void)tick:(CADisplayLink *)l
{
	CFTimeInterval now = l.timestamp;
	CGFloat dt = last ? MIN(now - last, 0.05) : 0;
	last = now;
	CGRect b = self.view.bounds;
	CGPoint c = logo.center;

	if (st == ST_CHARGE) {
		charge = MIN(charge + dt / CHARGE_TIME, 1);
		nextBuzz -= dt;
		if (nextBuzz <= 0) {
			[self buzz];
		}
		CGFloat k = 1 + 0.85 * pow(charge, 1.4), j = 7 * charge * charge;
		logo.transform = CGAffineTransformTranslate(CGAffineTransformMakeScale(k, k), rnd(-j, j) / k, rnd(-j, j) / k);
		if (charge >= 1) {
			[self burst];
		}
	}

	[CATransaction begin];
	[CATransaction setDisableActions:YES];
	CGFloat pull = (st == ST_CHARGE) ? charge : 0, speed = 1 + 2.5 * pull, m = 40;
	for (Sprite *d in drift) {
		CGFloat dx = c.x - d.p.x, dy = c.y - d.p.y, dl = MAX(hypot(dx, dy), 1);
		CGFloat decay = exp(-2.2 * dt);
		d.boost = CGPointMake(d.boost.x * decay, d.boost.y * decay);
		CGPoint p = d.p;
		p.x += (d.v.x * speed + dx / dl * 220 * pull + d.boost.x) * dt;
		p.y += (d.v.y * speed + dy / dl * 220 * pull + d.boost.y) * dt;
		if (p.x < -m) p.x += b.size.width + 2 * m;
		if (p.x > b.size.width + m) p.x -= b.size.width + 2 * m;
		if (p.y < -m) p.y += b.size.height + 2 * m;
		if (p.y > b.size.height + m) p.y -= b.size.height + 2 * m;
		d.p = p;
		d.ang += d.spin * speed * dt;
		d.layer.position = p;
		d.layer.transform = CATransform3DMakeRotation(d.ang, 0, 0, 1);
	}

	if (st == ST_GAME) {
		gameLeft -= dt;
		spawnIn -= dt;
		if (spawnIn <= 0) {
			[self spawn];
			spawnIn = 0.75 - 0.45 * (1 - gameLeft / GAME_TIME);
		}
		NSMutableArray *gone = [NSMutableArray array];
		for (Sprite *s in targets) {
			if (s.dead) {
				[gone addObject:s];
				continue;
			}
			s.age += dt;
			s.p = CGPointMake(s.p.x + s.v.x * dt, s.p.y + s.v.y * dt);
			s.ang += s.spin * dt;
			s.layer.position = s.p;
			s.layer.transform = CATransform3DMakeRotation(s.ang, 0, 0, 1);
			if (s.age > 1 && !CGRectContainsPoint(CGRectInset(b, -70, -70), s.p)) {
				[s.layer removeFromSuperlayer];
				[gone addObject:s];
			}
		}
		[targets removeObjectsInArray:gone];
		static int lastSec = -1;
		int sec = (int)ceil(MAX(gameLeft, 0));
		if (sec != lastSec) {
			lastSec = sec;
			[self setHud];
		}
		if (gameLeft <= 0) {
			[self endGame];
		}
	}
	[CATransaction commit];
}

- (BOOL)prefersStatusBarHidden { return YES; }
- (BOOL)prefersHomeIndicatorAutoHidden { return YES; }
@end

@interface MoofApp : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation MoofApp
- (BOOL)application:(UIApplication *)a didFinishLaunchingWithOptions:(NSDictionary *)o
{
	self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
	self.window.rootViewController = [MoofVC new];
	[self.window makeKeyAndVisible];
	return YES;
}
- (BOOL)application:(UIApplication *)a openURL:(NSURL *)u options:(NSDictionary *)o { return YES; }
@end

int
main(int argc, char **argv)
{
	@autoreleasepool {
		/* Our own pixel drawings. L = leaf. */
		APPLE_PX = @[
			@"......LL...",
			@".....LL....",
			@"..XXX.XXX..",
			@".XXXXXXXXX.",
			@"XXXXXXXXX..",
			@"XXXXXXXX...",
			@"XXXXXXXX...",
			@"XXXXXXXXX..",
			@"XXXXXXXXXXX",
			@".XXXXXXXXX.",
			@".XXXXXXXXX.",
			@"..XXX.XXX..",
			@"...........",
		];
		ANDROID_PX = @[
			@".X.......X.",
			@"..X.....X..",
			@"...XXXXX...",
			@"..XXXXXXX..",
			@".XXKXXXKXX.",
			@".XXXXXXXXX.",
			@"...........",
			@"X.XXXXXXX.X",
			@"X.XXXXXXX.X",
			@"X.XXXXXXX.X",
			@"..XXXXXXX..",
			@"...XX.XX...",
			@"...XX.XX...",
		];
		return UIApplicationMain(argc, argv, nil, NSStringFromClass([MoofApp class]));
	}
}
